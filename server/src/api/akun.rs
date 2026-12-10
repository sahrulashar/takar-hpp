//! Akun: daftar, masuk, keluar, ganti kata sandi, hapus akun, dan pemeriksa sesi.

use std::net::{IpAddr, SocketAddr};

use axum::extract::{ConnectInfo, FromRequestParts, State};
use axum::http::request::Parts;
use axum::http::{HeaderMap, StatusCode};
use axum::Json;
use serde::{Deserialize, Serialize};

use crate::api::{HasilApi, JsonMasuk, StateApp};
use crate::db::akun::{self, InfoAkun, SesiAktif};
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

impl FromRequestParts<StateApp> for Sesi {
    type Rejection = TakarError;

    async fn from_request_parts(parts: &mut Parts, app: &StateApp) -> Hasil<Self> {
        let token = token_dari(&parts.headers).ok_or_else(TakarError::belum_masuk)?;
        let hash_token = keamanan::hash_token(token);
        let sesi = akun::cek_sesi(&app.pool, &hash_token)
            .await?
            .ok_or_else(TakarError::belum_masuk)?;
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
fn ip_pengirim(parts_headers: &HeaderMap, koneksi: Option<&ConnectInfo<SocketAddr>>, app: &StateApp) -> String {
    if app.konfigurasi.di_belakang_proxy {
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
        Ok(IpMasuk(ip_pengirim(&parts.headers, koneksi, app)))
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
    let kunci_email = format!("masuk-email:{email}");
    app.pembatas.cek(&kunci_email)?;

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
            app.pembatas.hapus(&kunci_email);
            Ok(Json(sesi_baru(&app, d.id, d.usaha_id).await?))
        }
        _ => {
            app.pembatas_ip.catat_gagal(&kunci_ip);
            app.pembatas.catat_gagal(&kunci_email);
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

#[cfg(test)]
mod tests {
    use super::*;
    use axum::http::HeaderValue;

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
