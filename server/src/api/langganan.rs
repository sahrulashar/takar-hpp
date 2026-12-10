//! Langganan Pro lewat Google Play.
//!
//! Alur: aplikasi membeli lewat Google Play (dengan `obfuscatedAccountId` = id tagihan akun),
//! lalu mengirim token pembeliannya ke sini. Server menanyakan langsung ke Google
//! (bukan percaya pada aplikasi), memastikan pembelian milik akun ini, lalu memberi Pro
//! sampai tanggal berakhirnya langganan.

use axum::extract::State;
use axum::Json;
use serde::Deserialize;
use time::OffsetDateTime;

use crate::api::akun::AkunDto;
use crate::api::{HasilApi, JsonMasuk, Sesi, StateApp};
use crate::db::akun;
use crate::domain::langganan::{cek_produk, cek_token, ke_datetime_mysql, nilai, HakPro};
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
    sqlx::query(
        "UPDATE usaha SET pro_sampai = GREATEST(COALESCE(pro_sampai, ?), ?) WHERE id = ?",
    )
    .bind(&sampai)
    .bind(&sampai)
    .bind(usaha_id)
    .execute(&mut *tx)
    .await?;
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
    let data = play.periksa(token).await?;
    let hak = nilai(
        &data,
        &app.konfigurasi.produk_pro,
        &id_tagihan(app, usaha_id).await?,
        OffsetDateTime::now_utc(),
    )?;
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
