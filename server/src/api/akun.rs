//! Akun: daftar, masuk, keluar, ganti kata sandi, hapus akun, dan pemeriksa sesi.

use std::net::{IpAddr, SocketAddr};

use axum::extract::{ConnectInfo, FromRequestParts, State};
use axum::http::request::Parts;
use axum::http::{HeaderMap, StatusCode};
use axum::Json;
use serde::{Deserialize, Serialize};

use crate::api::{HasilApi, JsonMasuk, StateApp};
use crate::db::akun::{self, InfoAkun, SesiAktif};
use crate::db::kode_email;
use crate::email;
use crate::domain::paket::{BATAS_RESEP_GRATIS, HARI_RIWAYAT_GRATIS};
use crate::error::{Hasil, KodeError, TakarError};
use crate::keamanan::{self, cek_sandi_baru, rapikan_email};

/// Pengguna yang sedang masuk. Dipakai sebagai extractor di semua endpoint data:
/// tanpa header `Authorization: Bearer <token>` yang sah, permintaan ditolak 401.
#[derive(Debug, Clone, Copy)]
pub struct Sesi {
    pub pengguna_id: i64,
    pub usaha_id: i64,
    pub hash_token: [u8; 32],
}

impl Sesi {
    /// Hitung satu pekerjaan berat (PDF, backup, pulihkan) untuk akun ini; tolak jika lewat batas.
    pub fn cek_kerja_berat(&self, app: &StateApp) -> Hasil<()> {
        let kunci = format!("berat:{}", self.pengguna_id);
        app.pembatas_berat.cek(&kunci)?;
        app.pembatas_berat.catat_gagal(&kunci);
        Ok(())
    }

    pub fn aktif(&self) -> SesiAktif {
        SesiAktif {
            pengguna_id: self.pengguna_id,
            usaha_id: self.usaha_id,
        }
    }
}

/// Ambil token dari header `Authorization: Bearer ...`.
fn token_dari(headers: &HeaderMap) -> Option<&str> {
    let nilai = headers.get(axum::http::header::AUTHORIZATION)?.to_str().ok()?;
    let token = nilai.strip_prefix("Bearer ")?.trim();
    // Token kita selalu 43 karakter base64url; tolak yang aneh tanpa ke database.
    (token.len() == 43
        && token
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_'))
    .then_some(token)
}

/// Pengguna dari token jika ada dan sah; `None` jika tidak (tanpa menolak permintaan).
pub async fn sesi_opsional(app: &StateApp, headers: &HeaderMap) -> Option<i64> {
    let token = token_dari(headers)?;
    akun::cek_sesi(&app.pool, &keamanan::hash_token(token))
        .await
        .ok()
        .flatten()
        .map(|s| s.pengguna_id)
}

impl FromRequestParts<StateApp> for Sesi {
    type Rejection = TakarError;

    async fn from_request_parts(parts: &mut Parts, app: &StateApp) -> Hasil<Self> {
        let token = token_dari(&parts.headers).ok_or_else(TakarError::belum_masuk)?;
        let hash_token = keamanan::hash_token(token);
        let sesi = akun::cek_sesi(&app.pool, &hash_token)
            .await?
            .ok_or_else(TakarError::belum_masuk)?;
        // Batas umum per akun, supaya satu akun (atau tokennya yang bocor) tidak bisa
        // membanjiri server.
        let kunci = format!("permintaan:{}", sesi.pengguna_id);
        app.pembatas_permintaan.cek(&kunci)?;
        app.pembatas_permintaan.catat_gagal(&kunci);
        Ok(Sesi {
            pengguna_id: sesi.pengguna_id,
            usaha_id: sesi.usaha_id,
            hash_token,
        })
    }
}

/// Alamat IP pengirim, untuk pembatas percobaan login.
/// Di belakang reverse proxy (Caddy), pakai `TAKAR_PROXY=1` supaya IP diambil dari
/// `X-Forwarded-For` (entri paling kanan, yang ditambahkan proxy kita sendiri).
fn ip_pengirim(
    parts_headers: &HeaderMap,
    koneksi: Option<&ConnectInfo<SocketAddr>>,
    konfigurasi: &crate::api::Konfigurasi,
) -> String {
    if konfigurasi.ip_cloudflare {
        if let Some(ip) = parts_headers
            .get("cf-connecting-ip")
            .and_then(|v| v.to_str().ok())
            .and_then(|v| v.trim().parse::<IpAddr>().ok())
        {
            return ip.to_string();
        }
    }
    if konfigurasi.di_belakang_proxy {
        if let Some(ip) = parts_headers
            .get("x-forwarded-for")
            .and_then(|v| v.to_str().ok())
            .and_then(|v| v.rsplit(',').next())
            .and_then(|v| v.trim().parse::<IpAddr>().ok())
        {
            return ip.to_string();
        }
    }
    koneksi
        .map(|c| c.0.ip().to_string())
        .unwrap_or_else(|| "tidak-diketahui".into())
}

/// Info IP dari permintaan (tanpa gagal jika tidak ada).
pub struct IpMasuk(pub String);

impl FromRequestParts<StateApp> for IpMasuk {
    type Rejection = TakarError;

    async fn from_request_parts(parts: &mut Parts, app: &StateApp) -> Hasil<Self> {
        let koneksi = parts.extensions.get::<ConnectInfo<SocketAddr>>();
        Ok(IpMasuk(ip_pengirim(&parts.headers, koneksi, &app.konfigurasi)))
    }
}

#[derive(Debug, Deserialize)]
pub struct DaftarDto {
    pub email: String,
    pub sandi: String,
    #[serde(default)]
    pub nama_usaha: String,
}

#[derive(Debug, Deserialize)]
pub struct MasukDto {
    pub email: String,
    pub sandi: String,
}

#[derive(Debug, Deserialize)]
pub struct GantiSandiDto {
    pub sandi_lama: String,
    pub sandi_baru: String,
}

#[derive(Debug, Deserialize)]
pub struct HapusAkunDto {
    pub sandi: String,
}

#[derive(Debug, Serialize)]
pub struct AkunDto {
    pub email: String,
    pub nama_usaha: String,
    pub pro: bool,
    pub pro_sampai: Option<String>,
    pub jumlah_resep: i64,
    /// `null` jika Pro (tanpa batas).
    pub batas_resep: Option<i64>,
    /// `null` jika Pro (riwayat lengkap).
    pub hari_riwayat: Option<i64>,
    /// Dipakai aplikasi sebagai `obfuscatedAccountId` saat membeli di Google Play.
    pub id_tagihan: String,
    pub email_terverifikasi: bool,
    /// Boleh membuka halaman admin.
    pub admin: bool,
}

impl From<InfoAkun> for AkunDto {
    fn from(a: InfoAkun) -> Self {
        let pro = a.pro != 0;
        Self {
            email: a.email,
            nama_usaha: a.nama_usaha,
            pro,
            pro_sampai: a.pro_sampai,
            jumlah_resep: a.jumlah_resep,
            batas_resep: (!pro).then_some(BATAS_RESEP_GRATIS),
            hari_riwayat: (!pro).then_some(HARI_RIWAYAT_GRATIS),
            id_tagihan: a.id_tagihan,
            email_terverifikasi: a.email_terverifikasi != 0,
            admin: a.admin != 0,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct HasilMasukDto {
    /// Simpan di penyimpanan aman HP. Dikirim sebagai `Authorization: Bearer <token>`.
    pub token: String,
    pub akun: AkunDto,
}

/// Jalankan Argon2 di thread terpisah, dibatasi jumlah yang berjalan bersamaan
/// supaya banjir permintaan login tidak menghabiskan CPU & memori server.
async fn berat<T: Send + 'static>(
    app: &StateApp,
    kerja: impl FnOnce() -> T + Send + 'static,
) -> Hasil<T> {
    let _izin = app
        .antrean_hash
        .acquire()
        .await
        .map_err(|_| TakarError::new(KodeError::Database, "Server sedang sibuk"))?;
    tokio::task::spawn_blocking(kerja)
        .await
        .map_err(|_| TakarError::new(KodeError::Database, "Server sedang sibuk"))
}

async fn sesi_baru(app: &StateApp, pengguna_id: i64, usaha_id: i64) -> Hasil<HasilMasukDto> {
    let token = keamanan::buat_token();
    akun::buat_sesi(&app.pool, pengguna_id, &keamanan::hash_token(&token)).await?;
    let info = akun::info(
        &app.pool,
        SesiAktif {
            pengguna_id,
            usaha_id,
        },
    )
    .await?;
    Ok(HasilMasukDto {
        token,
        akun: info.into(),
    })
}

/// POST /api/akun/daftar
pub async fn daftar(
    State(app): State<StateApp>,
    IpMasuk(ip): IpMasuk,
    JsonMasuk(dto): JsonMasuk<DaftarDto>,
) -> Result<(StatusCode, Json<HasilMasukDto>), TakarError> {
    let kunci_ip = format!("daftar:{ip}");
    app.pembatas_ip.cek(&kunci_ip)?;
    let email = rapikan_email(&dto.email)?;
    cek_sandi_baru(&dto.sandi)?;
    // Setiap pendaftaran dihitung (berhasil atau tidak) supaya tidak bisa dipakai
    // untuk membuat akun massal atau menebak email terdaftar.
    app.pembatas_ip.catat_gagal(&kunci_ip);

    let sandi = dto.sandi.clone();
    let hash = berat(&app, move || keamanan::hash_sandi(&sandi)).await??;
    let pengguna_id = akun::daftar(
        &app.pool,
        &email,
        &hash,
        &keamanan::buat_id_tagihan(),
        &dto.nama_usaha,
    )
    .await?;
    let data = akun::cari_email(&app.pool, &email)
        .await?
        .ok_or_else(TakarError::belum_masuk)?;
    tracing::info!("akun baru #{pengguna_id}");
    // Kode verifikasi dikirim di latar; pendaftaran tidak gagal hanya karena email.
    let app_latar = app.clone();
    let email_latar = email.clone();
    tokio::spawn(async move {
        if let Err(e) = kirim_kode(&app_latar, pengguna_id, &email_latar, kode_email::VERIFIKASI).await {
            tracing::warn!("kode verifikasi akun #{pengguna_id} belum terkirim: {}", e.pesan);
        }
    });
    Ok((
        StatusCode::CREATED,
        Json(sesi_baru(&app, pengguna_id, data.usaha_id).await?),
    ))
}

/// POST /api/akun/masuk
pub async fn masuk(
    State(app): State<StateApp>,
    IpMasuk(ip): IpMasuk,
    JsonMasuk(dto): JsonMasuk<MasukDto>,
) -> HasilApi<HasilMasukDto> {
    let gagal = || {
        TakarError::new(
            KodeError::MasukGagal,
            "Email atau kata sandi salah",
        )
    };
    let kunci_ip = format!("masuk-ip:{ip}");
    app.pembatas_ip.cek(&kunci_ip)?;
    let email = rapikan_email(&dto.email).map_err(|_| gagal())?;
    // Per email+IP (ketat) dan per email dari semua IP (longgar): penyerang dari satu IP
    // tidak bisa mengunci pemilik akun yang masuk dari jaringan lain.
    let kunci_email_ip = format!("masuk-email-ip:{email}|{ip}");
    let kunci_email = format!("masuk-email:{email}");
    app.pembatas.cek(&kunci_email_ip)?;
    app.pembatas_akun.cek(&kunci_email)?;

    let data = akun::cari_email(&app.pool, &email).await?;
    // Tetap jalankan Argon2 walau email tidak ada, supaya waktunya sama.
    let hash = data
        .as_ref()
        .map(|d| d.hash_sandi.clone())
        .unwrap_or_else(|| keamanan::hash_pengganti().to_string());
    let sandi = dto.sandi;
    let cocok = berat(&app, move || keamanan::sandi_cocok(&sandi, &hash)).await?;

    match data {
        Some(d) if cocok => {
            app.pembatas.hapus(&kunci_email_ip);
            Ok(Json(sesi_baru(&app, d.id, d.usaha_id).await?))
        }
        _ => {
            app.pembatas_ip.catat_gagal(&kunci_ip);
            app.pembatas.catat_gagal(&kunci_email_ip);
            app.pembatas_akun.catat_gagal(&kunci_email);
            Err(gagal())
        }
    }
}

/// POST /api/akun/keluar: hapus sesi HP ini.
pub async fn keluar(State(app): State<StateApp>, sesi: Sesi) -> Result<StatusCode, TakarError> {
    akun::hapus_sesi(&app.pool, &sesi.hash_token).await?;
    Ok(StatusCode::NO_CONTENT)
}

/// GET /api/akun
pub async fn info(State(app): State<StateApp>, sesi: Sesi) -> HasilApi<AkunDto> {
    crate::api::langganan::periksa_ulang_jika_perlu(&app, sesi.usaha_id).await;
    Ok(Json(akun::info(&app.pool, sesi.aktif()).await?.into()))
}

/// Periksa kata sandi akun yang sedang masuk (untuk aksi sensitif).
async fn cek_sandi_sekarang(app: &StateApp, sesi: &Sesi, sandi: String) -> Hasil<()> {
    let kunci = format!("sandi:{}", sesi.pengguna_id);
    app.pembatas.cek(&kunci)?;
    let hash = akun::hash_sandi(&app.pool, sesi.pengguna_id).await?;
    let cocok = berat(app, move || keamanan::sandi_cocok(&sandi, &hash)).await?;
    if !cocok {
        app.pembatas.catat_gagal(&kunci);
        return Err(TakarError::new(
            KodeError::MasukGagal,
            "Kata sandi salah",
        ));
    }
    app.pembatas.hapus(&kunci);
    Ok(())
}

/// PUT /api/akun/sandi: ganti kata sandi; HP lain otomatis keluar.
pub async fn ganti_sandi(
    State(app): State<StateApp>,
    sesi: Sesi,
    JsonMasuk(dto): JsonMasuk<GantiSandiDto>,
) -> Result<StatusCode, TakarError> {
    cek_sandi_baru(&dto.sandi_baru)?;
    cek_sandi_sekarang(&app, &sesi, dto.sandi_lama).await?;
    let baru = dto.sandi_baru;
    let hash = berat(&app, move || keamanan::hash_sandi(&baru)).await??;
    akun::ganti_sandi(&app.pool, sesi.pengguna_id, &hash, &sesi.hash_token).await?;
    Ok(StatusCode::NO_CONTENT)
}

/// POST /api/akun/hapus: hapus akun & semua data. Wajib kata sandi.
pub async fn hapus(
    State(app): State<StateApp>,
    sesi: Sesi,
    JsonMasuk(dto): JsonMasuk<HapusAkunDto>,
) -> Result<StatusCode, TakarError> {
    cek_sandi_sekarang(&app, &sesi, dto.sandi).await?;
    akun::hapus(&app.pool, sesi.aktif()).await?;
    tracing::info!("akun #{} dihapus", sesi.pengguna_id);
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Debug, Deserialize)]
pub struct LupaSandiDto {
    pub email: String,
}

#[derive(Debug, Deserialize)]
pub struct ResetSandiDto {
    pub email: String,
    pub kode: String,
    pub sandi_baru: String,
}

#[derive(Debug, Deserialize)]
pub struct VerifikasiDto {
    pub kode: String,
}

fn kode_salah() -> TakarError {
    TakarError::new(
        KodeError::KodeTidakSah,
        "Kode salah atau sudah kedaluwarsa. Minta kode baru jika perlu.",
    )
}

/// Kode harus tepat 6 angka (cek murah sebelum ke database).
fn kode_wajar(kode: &str) -> Hasil<&str> {
    let k = kode.trim();
    if k.len() == 6 && k.bytes().all(|b| b.is_ascii_digit()) {
        Ok(k)
    } else {
        Err(kode_salah())
    }
}

/// Buat kode baru lalu kirim lewat email. `Ok(false)` jika masih dalam jeda.
pub(crate) async fn kirim_kode(app: &StateApp, pengguna_id: i64, ke: &str, tujuan: &str) -> Hasil<bool> {
    let kode = keamanan::buat_kode();
    let hash = keamanan::hash_kode(pengguna_id, tujuan, &kode);
    if !kode_email::simpan(&app.pool, pengguna_id, tujuan, &hash).await? {
        return Ok(false);
    }
    let surat = if tujuan == kode_email::RESET {
        email::email_reset(ke, &kode)
    } else {
        email::email_verifikasi(ke, &kode)
    };
    app.email.kirim(&surat).await?;
    Ok(true)
}

/// POST /api/akun/lupa-sandi: kirim kode reset ke email.
///
/// Jawabannya selalu 204, terdaftar atau tidak, supaya tidak bisa dipakai menebak
/// email yang terdaftar. Email dikirim di latar agar waktunya juga tidak membocorkan.
pub async fn lupa_sandi(
    State(app): State<StateApp>,
    IpMasuk(ip): IpMasuk,
    JsonMasuk(dto): JsonMasuk<LupaSandiDto>,
) -> Result<StatusCode, TakarError> {
    let kunci_ip = format!("lupa-ip:{ip}");
    app.pembatas_ip.cek(&kunci_ip)?;
    let email = rapikan_email(&dto.email)?;
    let kunci_email = format!("lupa:{email}");
    app.pembatas.cek(&kunci_email)?;
    // Setiap permintaan dihitung supaya tidak bisa dipakai membanjiri kotak masuk orang.
    app.pembatas_ip.catat_gagal(&kunci_ip);
    app.pembatas.catat_gagal(&kunci_email);

    if let Some(data) = akun::cari_email(&app.pool, &email).await? {
        let app_latar = app.clone();
        tokio::spawn(async move {
            if let Err(e) = kirim_kode(&app_latar, data.id, &email, kode_email::RESET).await {
                tracing::warn!("kode reset akun #{} belum terkirim: {}", data.id, e.pesan);
            }
        });
    }
    Ok(StatusCode::NO_CONTENT)
}

/// POST /api/akun/reset-sandi: ganti sandi dengan kode dari email, lalu langsung masuk.
/// Semua HP lain dikeluarkan.
pub async fn reset_sandi(
    State(app): State<StateApp>,
    IpMasuk(ip): IpMasuk,
    JsonMasuk(dto): JsonMasuk<ResetSandiDto>,
) -> HasilApi<HasilMasukDto> {
    let kunci_ip = format!("reset-ip:{ip}");
    app.pembatas_ip.cek(&kunci_ip)?;
    let email = rapikan_email(&dto.email).map_err(|_| kode_salah())?;
    let kunci_email = format!("reset:{email}");
    app.pembatas.cek(&kunci_email)?;
    cek_sandi_baru(&dto.sandi_baru)?;
    let kode = kode_wajar(&dto.kode).inspect_err(|_| {
        app.pembatas_ip.catat_gagal(&kunci_ip);
        app.pembatas.catat_gagal(&kunci_email);
    })?;

    let gagal = |app: &StateApp| {
        app.pembatas_ip.catat_gagal(&kunci_ip);
        app.pembatas.catat_gagal(&kunci_email);
        kode_salah()
    };
    let Some(data) = akun::cari_email(&app.pool, &email).await? else {
        return Err(gagal(&app));
    };
    let hash_kode = keamanan::hash_kode(data.id, kode_email::RESET, kode);
    let baru = dto.sandi_baru;
    let hash_sandi = berat(&app, move || keamanan::hash_sandi(&baru)).await??;

    let mut tx = app.pool.begin().await?;
    let cocok = kode_email::pakai(&mut tx, data.id, kode_email::RESET, &hash_kode).await?;
    if cocok {
        akun::reset_sandi(&mut tx, data.id, &hash_sandi).await?;
    }
    tx.commit().await?;
    if !cocok {
        return Err(gagal(&app));
    }
    app.pembatas.hapus(&kunci_email);
    app.pembatas_akun.hapus(&format!("masuk-email:{email}"));
    app.pembatas.hapus(&format!("masuk-email-ip:{email}|{ip}"));
    tracing::info!("sandi akun #{} diatur ulang lewat email", data.id);
    Ok(Json(sesi_baru(&app, data.id, data.usaha_id).await?))
}

/// POST /api/akun/verifikasi/kirim: kirim (ulang) kode verifikasi ke email akun ini.
pub async fn kirim_verifikasi(State(app): State<StateApp>, sesi: Sesi) -> Result<StatusCode, TakarError> {
    let (email, sudah) = akun::email_dan_status(&app.pool, sesi.pengguna_id).await?;
    if sudah {
        return Ok(StatusCode::NO_CONTENT);
    }
    let kunci = format!("kirim-verif:{}", sesi.pengguna_id);
    app.pembatas.cek(&kunci)?;
    if !kirim_kode(&app, sesi.pengguna_id, &email, kode_email::VERIFIKASI).await? {
        return Err(TakarError::new(
            KodeError::TerlaluBanyak,
            "Kode baru saja dikirim. Tunggu satu menit sebelum minta lagi.",
        ));
    }
    app.pembatas.catat_gagal(&kunci);
    Ok(StatusCode::NO_CONTENT)
}

/// POST /api/akun/verifikasi: cocokkan kode verifikasi email.
pub async fn verifikasi(
    State(app): State<StateApp>,
    sesi: Sesi,
    JsonMasuk(dto): JsonMasuk<VerifikasiDto>,
) -> HasilApi<AkunDto> {
    let kunci = format!("verif:{}", sesi.pengguna_id);
    app.pembatas.cek(&kunci)?;
    let (_, sudah) = akun::email_dan_status(&app.pool, sesi.pengguna_id).await?;
    if !sudah {
        let kode = kode_wajar(&dto.kode).inspect_err(|_| app.pembatas.catat_gagal(&kunci))?;
        let hash = keamanan::hash_kode(sesi.pengguna_id, kode_email::VERIFIKASI, kode);
        let mut tx = app.pool.begin().await?;
        let cocok = kode_email::pakai(&mut tx, sesi.pengguna_id, kode_email::VERIFIKASI, &hash).await?;
        if cocok {
            akun::tandai_terverifikasi(&mut tx, sesi.pengguna_id).await?;
        }
        tx.commit().await?;
        if !cocok {
            app.pembatas.catat_gagal(&kunci);
            return Err(kode_salah());
        }
        app.pembatas.hapus(&kunci);
    }
    Ok(Json(akun::info(&app.pool, sesi.aktif()).await?.into()))
}

#[cfg(test)]
mod tests {
    use super::*;
    use axum::http::HeaderValue;

    #[test]
    fn ip_pengirim_sesuai_mode_proxy() {
        use crate::api::Konfigurasi;
        let koneksi = ConnectInfo(SocketAddr::from(([10, 0, 0, 9], 5000)));
        let mut h = HeaderMap::new();
        h.insert("x-forwarded-for", HeaderValue::from_static("6.6.6.6, 1.2.3.4"));
        h.insert("cf-connecting-ip", HeaderValue::from_static("5.6.7.8"));
        let langsung = Konfigurasi::default();
        let caddy = Konfigurasi { di_belakang_proxy: true, ..Default::default() };
        let cf = Konfigurasi { di_belakang_proxy: true, ip_cloudflare: true, ..Default::default() };
        // Tanpa proxy: header diabaikan (bisa dipalsukan klien).
        assert_eq!(ip_pengirim(&h, Some(&koneksi), &langsung), "10.0.0.9");
        // Caddy: entri X-Forwarded-For paling kanan (yang ditambahkan proxy kita).
        assert_eq!(ip_pengirim(&h, Some(&koneksi), &caddy), "1.2.3.4");
        // Cloudflare: CF-Connecting-IP; jika tidak ada, kembali ke X-Forwarded-For.
        assert_eq!(ip_pengirim(&h, Some(&koneksi), &cf), "5.6.7.8");
        h.remove("cf-connecting-ip");
        assert_eq!(ip_pengirim(&h, Some(&koneksi), &cf), "1.2.3.4");
    }

    #[test]
    fn token_hanya_dari_bearer_yang_wajar() {
        let mut h = HeaderMap::new();
        assert!(token_dari(&h).is_none());
        let t = keamanan::buat_token();
        h.insert("authorization", HeaderValue::from_str(&format!("Bearer {t}")).unwrap());
        assert_eq!(token_dari(&h), Some(t.as_str()));
        for salah in ["Basic abc", "Bearer ", "Bearer pendek", &format!("Bearer {t}x"), &format!("Bearer {}!", &t[..42])] {
            h.insert("authorization", HeaderValue::from_str(salah).unwrap());
            assert!(token_dari(&h).is_none(), "{salah}");
        }
    }
}
