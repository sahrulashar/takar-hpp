//! Langganan Pro lewat Google Play.
//!
//! Alur: aplikasi membeli lewat Google Play (dengan `obfuscatedAccountId` = id tagihan akun),
//! lalu mengirim token pembeliannya ke sini. Server menanyakan langsung ke Google
//! (bukan percaya pada aplikasi), memastikan pembelian milik akun ini, lalu memberi Pro
//! sampai tanggal berakhirnya langganan.

use axum::extract::{Query, State};
use axum::http::StatusCode;
use axum::Json;
use base64::Engine;
use serde::Deserialize;
use time::OffsetDateTime;

use crate::api::akun::AkunDto;
use crate::api::{HasilApi, JsonMasuk, Sesi, StateApp};
use crate::db::akun;
use crate::domain::langganan::{
    cek_produk, cek_token, ke_datetime_mysql, nilai, HakPro, LanggananPlay, STATUS_AKTIF,
};
use crate::error::{Hasil, KodeError, TakarError};
use crate::keamanan;

#[derive(Debug, Deserialize)]
pub struct PembelianDto {
    pub produk_id: String,
    pub token_pembelian: String,
}

fn belum_aktif() -> TakarError {
    TakarError::new(
        KodeError::PembayaranTidakTersedia,
        "Pembayaran belum tersedia di server ini",
    )
}

/// Simpan hak Pro dari satu token pembelian. Token yang sudah terikat ke usaha lain ditolak.
async fn simpan_hak(app: &StateApp, usaha_id: i64, token: &str, hak: &HakPro, status: &str) -> Hasil<()> {
    let hash = keamanan::hash_token(token);
    let mut tx = app.pool.begin().await?;
    let pemilik: Option<i64> =
        sqlx::query_scalar("SELECT usaha_id FROM langganan WHERE hash_token = ? FOR UPDATE")
            .bind(&hash[..])
            .fetch_optional(&mut *tx)
            .await?;
    if pemilik.is_some_and(|p| p != usaha_id) {
        return Err(TakarError::new(
            KodeError::PembelianSudahDipakai,
            "Pembelian ini sudah dipakai akun lain",
        ));
    }
    let sampai = ke_datetime_mysql(hak.sampai);
    sqlx::query(
        "INSERT INTO langganan (usaha_id, produk, hash_token, token_pembelian, berlaku_sampai, status) \
         VALUES (?, ?, ?, ?, ?, ?) \
         ON DUPLICATE KEY UPDATE produk = VALUES(produk), berlaku_sampai = VALUES(berlaku_sampai), \
         status = VALUES(status), diperbarui_pada = UTC_TIMESTAMP()",
    )
    .bind(usaha_id)
    .bind(&hak.produk)
    .bind(&hash[..])
    .bind(token)
    .bind(&sampai)
    .bind(status)
    .execute(&mut *tx)
    .await?;
    // Dihitung ulang (bukan hanya diperpanjang): jika Google memendekkan masa berlaku
    // (mis. refund), Pro ikut memendek.
    crate::db::usaha::hitung_ulang_pro(&mut tx, usaha_id).await?;
    tx.commit().await?;
    Ok(())
}

/// Tandai langganan milik usaha ini tidak aktif lagi (kedaluwarsa, di-refund, dicabut),
/// lalu hitung ulang Pro. Token milik usaha lain tidak tersentuh.
async fn tandai_tidak_aktif(app: &StateApp, usaha_id: i64, token: &str, status: &str) -> Hasil<()> {
    let mut tx = app.pool.begin().await?;
    let berubah = sqlx::query(
        "UPDATE langganan SET status = ?, diperbarui_pada = UTC_TIMESTAMP() \
         WHERE hash_token = ? AND usaha_id = ?",
    )
    .bind(status)
    .bind(&keamanan::hash_token(token)[..])
    .bind(usaha_id)
    .execute(&mut *tx)
    .await?
    .rows_affected();
    if berubah > 0 {
        crate::db::usaha::hitung_ulang_pro(&mut tx, usaha_id).await?;
        tracing::info!("langganan usaha #{usaha_id} tidak aktif lagi ({status})");
    }
    tx.commit().await?;
    Ok(())
}

async fn id_tagihan(app: &StateApp, usaha_id: i64) -> Hasil<String> {
    sqlx::query_scalar("SELECT id_tagihan FROM pengguna WHERE usaha_id = ?")
        .bind(usaha_id)
        .fetch_optional(&app.pool)
        .await?
        .ok_or_else(TakarError::belum_masuk)
}

/// Periksa satu token ke Google, simpan hasilnya, dan acknowledge bila perlu.
async fn proses(app: &StateApp, usaha_id: i64, token: &str) -> Hasil<()> {
    let play = app.play.as_ref().ok_or_else(belum_aktif)?;
    let data = match play.periksa(token).await {
        Ok(d) => d,
        Err(e) => {
            // Google tidak lagi mengenal pembelian ini (mis. kedaluwarsa lama / dihapus).
            if e.kode == KodeError::PembelianTidakSah {
                tandai_tidak_aktif(app, usaha_id, token, "TIDAK_DITEMUKAN").await?;
            }
            return Err(e);
        }
    };
    proses_data(app, usaha_id, token, data).await
}

/// Lanjutan [`proses`] setelah data dari Google didapat.
async fn proses_data(app: &StateApp, usaha_id: i64, token: &str, data: LanggananPlay) -> Hasil<()> {
    let play = app.play.as_ref().ok_or_else(belum_aktif)?;
    let hak = match nilai(
        &data,
        &app.konfigurasi.produk_pro,
        &id_tagihan(app, usaha_id).await?,
        OffsetDateTime::now_utc(),
    ) {
        Ok(h) => h,
        Err(e) => {
            // Status Google (mis. EXPIRED setelah refund) jadi status baris kita. Status
            // "aktif" yang tetap gagal dinilai (masa berlaku lewat) dicatat TIDAK_AKTIF.
            let status = if STATUS_AKTIF.contains(&data.status.as_str()) || data.status.is_empty() {
                "TIDAK_AKTIF"
            } else {
                data.status.as_str()
            };
            tandai_tidak_aktif(app, usaha_id, token, status).await?;
            return Err(e);
        }
    };
    simpan_hak(app, usaha_id, token, &hak, &data.status).await?;
    if data.perlu_diakui {
        // Gagal acknowledge tidak membatalkan Pro; aplikasi juga mengakui lewat Play Billing.
        if let Err(e) = play.akui(&hak.produk, token).await {
            tracing::warn!("acknowledge gagal: {}", e.pesan);
        }
    }
    Ok(())
}

/// POST /api/langganan/google
pub async fn google(
    State(app): State<StateApp>,
    sesi: Sesi,
    JsonMasuk(dto): JsonMasuk<PembelianDto>,
) -> HasilApi<AkunDto> {
    if app.play.is_none() {
        return Err(belum_aktif());
    }
    cek_produk(&dto.produk_id)?;
    cek_token(&dto.token_pembelian)?;
    if !app.konfigurasi.produk_pro.contains(&dto.produk_id) {
        return Err(TakarError::new(
            KodeError::PembelianTidakSah,
            "Produk tidak dikenal",
        ));
    }
    let kunci = format!("langganan:{}", sesi.pengguna_id);
    app.pembatas.cek(&kunci)?;
    if let Err(e) = proses(&app, sesi.usaha_id, &dto.token_pembelian).await {
        if e.kode == KodeError::PembelianTidakSah || e.kode == KodeError::PembelianSudahDipakai {
            app.pembatas.catat_gagal(&kunci);
        }
        return Err(e);
    }
    Ok(Json(akun::info(&app.pool, sesi.aktif()).await?.into()))
}

/// Saat Pro sudah/hampir habis, tanyakan ulang ke Google apakah langganan diperpanjang.
/// Paling sering sekali per jam per langganan. Gagal = diam (Pro tidak diubah).
pub async fn periksa_ulang_jika_perlu(app: &StateApp, usaha_id: i64) {
    if app.play.is_none() {
        return;
    }
    let token: Option<String> = match sqlx::query_scalar(
        "SELECT l.token_pembelian FROM langganan l JOIN usaha u ON u.id = l.usaha_id \
         WHERE l.usaha_id = ? \
           AND COALESCE(u.pro_sampai, UTC_TIMESTAMP()) < UTC_TIMESTAMP() + INTERVAL 1 DAY \
           AND l.diperbarui_pada < UTC_TIMESTAMP() - INTERVAL 1 HOUR \
         ORDER BY l.berlaku_sampai DESC LIMIT 1",
    )
    .bind(usaha_id)
    .fetch_optional(&app.pool)
    .await
    {
        Ok(t) => t,
        Err(e) => {
            tracing::warn!("periksa ulang langganan: {e}");
            return;
        }
    };
    let Some(token) = token else { return };
    // Catat waktu pemeriksaan dulu, supaya gagal pun tidak diulang terus-menerus.
    let _ = sqlx::query(
        "UPDATE langganan SET diperbarui_pada = UTC_TIMESTAMP() WHERE hash_token = ?",
    )
    .bind(&keamanan::hash_token(&token)[..])
    .execute(&app.pool)
    .await;
    if let Err(e) = proses(app, usaha_id, &token).await {
        tracing::info!("langganan usaha #{usaha_id} tidak diperpanjang: {}", e.pesan);
    }
}

/// Periksa ulang pembelian yang dibatalkan / di-refund / di-chargeback di Google Play
/// (Voided Purchases API, 30 hari terakhir). Daftar itu hanya pemicu: status akhirnya tetap
/// ditanyakan ke Google per token, jadi refund yang tidak mencabut akses tidak memutus Pro.
/// Token yang sudah diperiksa setelah waktu pembatalannya dilewati. Mengembalikan jumlah
/// token yang diperiksa.
pub async fn proses_pembatalan(app: &StateApp) -> Hasil<usize> {
    let Some(play) = app.play.as_ref() else {
        return Ok(0);
    };
    let mut diperiksa = 0;
    for (token, ms) in play.dibatalkan().await? {
        if cek_token(&token).is_err() {
            continue;
        }
        let Ok(waktu) = OffsetDateTime::from_unix_timestamp(ms.div_euclid(1000)) else {
            continue;
        };
        let usaha: Option<i64> = sqlx::query_scalar(
            "SELECT usaha_id FROM langganan WHERE hash_token = ? AND diperbarui_pada <= ?",
        )
        .bind(&keamanan::hash_token(&token)[..])
        .bind(ke_datetime_mysql(waktu))
        .fetch_optional(&app.pool)
        .await?;
        let Some(usaha_id) = usaha else { continue };
        diperiksa += 1;
        match proses(app, usaha_id, &token).await {
            Ok(()) => tracing::info!("pembelian usaha #{usaha_id} dibatalkan, tapi Google masih aktif"),
            Err(e) if e.kode == KodeError::PembelianTidakSah => {}
            Err(e) => tracing::warn!("periksa pembatalan usaha #{usaha_id}: {}", e.pesan),
        }
    }
    Ok(diperiksa)
}

/// Jalankan [`proses_pembatalan`] di latar setiap jam (hanya jika Google Play aktif).
pub fn pantau_pembatalan(app: StateApp) {
    if app.play.is_none() {
        return;
    }
    tokio::spawn(async move {
        let mut jam = tokio::time::interval(std::time::Duration::from_secs(60 * 60));
        loop {
            jam.tick().await;
            match proses_pembatalan(&app).await {
                Ok(0) => {}
                Ok(n) => tracing::info!("pembatalan Google Play: {n} pembelian diperiksa ulang"),
                Err(e) => tracing::warn!("pembatalan Google Play gagal dibaca: {}", e.pesan),
            }
        }
    });
}

// ---------- Notifikasi langsung dari Google Play (RTDN) ----------

#[derive(Debug, Deserialize)]
pub struct KunciRtdn {
    #[serde(default)]
    kunci: String,
}

/// Pesan push Google Cloud Pub/Sub.
#[derive(Debug, Deserialize)]
pub struct PesanPubSub {
    message: IsiPubSub,
}

#[derive(Debug, Deserialize)]
struct IsiPubSub {
    #[serde(default)]
    data: String,
}

#[derive(Debug, Deserialize, Default)]
#[serde(rename_all = "camelCase", default)]
struct NotifikasiPlay {
    package_name: String,
    subscription_notification: Option<NotifikasiToken>,
    voided_purchase_notification: Option<NotifikasiToken>,
}

#[derive(Debug, Deserialize, Default)]
#[serde(rename_all = "camelCase", default)]
struct NotifikasiToken {
    purchase_token: String,
}

/// Token baru (belum pernah dilaporkan aplikasi): pemiliknya dicari dari
/// `obfuscatedAccountId` yang tercatat di Google, lalu diproses seperti biasa.
async fn proses_token_baru(app: &StateApp, token: &str) -> Hasil<()> {
    let play = app.play.as_ref().ok_or_else(belum_aktif)?;
    let data = play.periksa(token).await?;
    let Some(id_akun) = data.id_akun.as_deref() else {
        return Err(TakarError::new(
            KodeError::PembelianTidakSah,
            "Pembelian tanpa id akun",
        ));
    };
    let usaha_id: i64 = sqlx::query_scalar("SELECT usaha_id FROM pengguna WHERE id_tagihan = ?")
        .bind(id_akun)
        .fetch_optional(&app.pool)
        .await?
        .ok_or_else(|| {
            TakarError::new(KodeError::PembelianTidakSah, "Pemilik pembelian tidak dikenal")
        })?;
    proses_data(app, usaha_id, token, data).await
}

/// POST /api/langganan/rtdn?kunci=RAHASIA
///
/// Real-time developer notifications dari Google Play lewat Pub/Sub push. Isi notifikasi
/// hanya PEMICU: status sebenarnya selalu ditanyakan langsung ke Google, jadi notifikasi
/// palsu tidak bisa memberi Pro. Dengan ini Pro aktif / diperpanjang / dicabut walau
/// aplikasi tidak dibuka (mis. bayar tertunda di minimarket, perpanjangan bulanan), dan
/// pembelian di-acknowledge sebelum batas 3 hari Google.
///
/// Balasan 2xx = pesan selesai (termasuk yang sengaja diabaikan); 5xx = Pub/Sub mengulang.
pub async fn rtdn(
    State(app): State<StateApp>,
    Query(q): Query<KunciRtdn>,
    JsonMasuk(pesan): JsonMasuk<PesanPubSub>,
) -> Result<StatusCode, TakarError> {
    use subtle::ConstantTimeEq;
    let sah = match (&app.konfigurasi.rtdn_kunci, &app.play) {
        (Some(kunci), Some(_)) => bool::from(kunci.as_bytes().ct_eq(q.kunci.as_bytes())),
        _ => false,
    };
    if !sah {
        return Err(TakarError::tidak_ditemukan("Alamat tidak ditemukan"));
    }
    app.pembatas_permintaan.cek("rtdn")?;
    app.pembatas_permintaan.catat_gagal("rtdn");

    let Ok(mentah) = base64::engine::general_purpose::STANDARD.decode(pesan.message.data.trim())
    else {
        tracing::warn!("RTDN: data bukan base64, diabaikan");
        return Ok(StatusCode::NO_CONTENT);
    };
    let Ok(notif) = serde_json::from_slice::<NotifikasiPlay>(&mentah) else {
        tracing::warn!("RTDN: isi bukan JSON notifikasi Play, diabaikan");
        return Ok(StatusCode::NO_CONTENT);
    };
    if notif.package_name != app.konfigurasi.play_paket {
        tracing::warn!("RTDN: paket {} bukan paket kita, diabaikan", notif.package_name);
        return Ok(StatusCode::NO_CONTENT);
    }
    let Some(token) = notif
        .subscription_notification
        .or(notif.voided_purchase_notification)
        .map(|n| n.purchase_token)
    else {
        tracing::info!("RTDN: notifikasi uji / bukan langganan diterima");
        return Ok(StatusCode::NO_CONTENT);
    };
    if cek_token(&token).is_err() {
        return Ok(StatusCode::NO_CONTENT);
    }

    let pemilik: Option<i64> =
        sqlx::query_scalar("SELECT usaha_id FROM langganan WHERE hash_token = ?")
            .bind(&keamanan::hash_token(&token)[..])
            .fetch_optional(&app.pool)
            .await?;
    let hasil = match pemilik {
        Some(usaha_id) => proses(&app, usaha_id, &token).await,
        None => proses_token_baru(&app, &token).await,
    };
    match hasil {
        Ok(()) => Ok(StatusCode::NO_CONTENT),
        // Tidak sah / sudah tidak aktif / bukan milik akun kita: selesai, jangan diulang.
        Err(e)
            if matches!(
                e.kode,
                KodeError::PembelianTidakSah | KodeError::PembelianSudahDipakai
            ) =>
        {
            tracing::info!("RTDN: {}", e.pesan);
            Ok(StatusCode::NO_CONTENT)
        }
        // Google / database sedang gangguan: biarkan Pub/Sub mengulang.
        Err(e) => Err(e),
    }
}
