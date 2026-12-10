//! Halaman admin: ringkasan, daftar pengguna, tindakan bantuan, laporan galat, jejak admin.
//!
//! Semua endpoint di sini hanya untuk pengguna dengan `admin = 1` (diberikan lewat perintah
//! server `takar_server admin <email>`). Bukan admin → 404, supaya keberadaannya tidak terlihat.

use axum::extract::{FromRequestParts, State};
use axum::http::request::Parts;
use axum::http::StatusCode;
use axum::Json;
use serde::{Deserialize, Serialize};

use super::akun::kirim_kode;
use super::{HasilApi, IdPath, JsonMasuk, QueryMasuk, Sesi, StateApp};
use crate::db::admin::{self, BarisLog, BarisPengguna, Ringkasan};
use crate::db::galat::{self, BarisGalat};
use crate::db::{akun, kode_email};
use crate::error::{Hasil, KodeError, TakarError};

/// Pengguna yang sedang masuk DAN admin.
#[derive(Debug, Clone, Copy)]
pub struct Admin(pub Sesi);

impl FromRequestParts<StateApp> for Admin {
    type Rejection = TakarError;

    async fn from_request_parts(parts: &mut Parts, app: &StateApp) -> Hasil<Self> {
        let sesi = Sesi::from_request_parts(parts, app).await?;
        if !admin::adalah_admin(&app.pool, sesi.pengguna_id).await? {
            return Err(TakarError::tidak_ditemukan("Alamat API tidak dikenal"));
        }
        Ok(Admin(sesi))
    }
}

#[derive(Debug, Clone, Serialize)]
pub struct PenggunaAdminDto {
    pub id: i64,
    pub email: String,
    pub nama_usaha: String,
    pub dibuat_pada: String,
    pub terakhir_masuk: Option<String>,
    pub pro_sampai: Option<String>,
    pub pro: bool,
    pub email_terverifikasi: bool,
    pub admin: bool,
    pub jumlah_resep: i64,
    pub jumlah_bahan: i64,
}

impl From<BarisPengguna> for PenggunaAdminDto {
    fn from(b: BarisPengguna) -> Self {
        Self {
            id: b.id,
            email: b.email,
            nama_usaha: b.nama_usaha,
            dibuat_pada: b.dibuat_pada,
            terakhir_masuk: b.terakhir_masuk,
            pro_sampai: b.pro_sampai,
            pro: b.pro != 0,
            email_terverifikasi: b.email_terverifikasi != 0,
            admin: b.admin != 0,
            jumlah_resep: b.jumlah_resep,
            jumlah_bahan: b.jumlah_bahan,
        }
    }
}

#[derive(Debug, Deserialize)]
pub struct CariQuery {
    #[serde(default)]
    pub cari: String,
    #[serde(default)]
    pub halaman: i64,
}

#[derive(Debug, Deserialize)]
pub struct GalatQuery {
    #[serde(default)]
    pub sumber: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct ProDto {
    /// Tambah sekian hari; 0 = cabut Pro.
    pub hari: i64,
}

#[derive(Debug, Serialize)]
pub struct JumlahDto {
    pub jumlah: u64,
}

/// GET /api/admin/ringkasan
pub async fn ringkasan(State(app): State<StateApp>, _: Admin) -> HasilApi<Ringkasan> {
    Ok(Json(admin::ringkasan(&app.pool).await?))
}

/// GET /api/admin/pengguna?cari=&halaman=
pub async fn daftar_pengguna(
    State(app): State<StateApp>,
    _: Admin,
    QueryMasuk(q): QueryMasuk<CariQuery>,
) -> HasilApi<Vec<PenggunaAdminDto>> {
    let baris = admin::daftar_pengguna(&app.pool, &q.cari, q.halaman).await?;
    Ok(Json(baris.into_iter().map(Into::into).collect()))
}

/// POST /api/admin/pengguna/{id}/pro  `{"hari": 30}` (0 = cabut)
pub async fn atur_pro(
    State(app): State<StateApp>,
    Admin(sesi): Admin,
    IdPath(id): IdPath<i64>,
    JsonMasuk(dto): JsonMasuk<ProDto>,
) -> HasilApi<PenggunaAdminDto> {
    if !(0..=3650).contains(&dto.hari) {
        return Err(TakarError::validasi("Jumlah hari harus 0 sampai 3650"));
    }
    let target = admin::satu_pengguna(&app.pool, id).await?;
    akun::beri_pro_id(&app.pool, id, dto.hari).await?;
    let (aksi, rinci) = if dto.hari == 0 {
        ("CABUT_PRO", String::new())
    } else {
        ("BERI_PRO", format!("+{} hari", dto.hari))
    };
    admin::catat(&app.pool, sesi.pengguna_id, aksi, &target.email, &rinci).await?;
    Ok(Json(admin::satu_pengguna(&app.pool, id).await?.into()))
}

/// POST /api/admin/pengguna/{id}/keluarkan: keluarkan dari semua HP (mis. HP hilang).
pub async fn keluarkan(
    State(app): State<StateApp>,
    Admin(sesi): Admin,
    IdPath(id): IdPath<i64>,
) -> HasilApi<JumlahDto> {
    let target = admin::satu_pengguna(&app.pool, id).await?;
    let jumlah = admin::keluarkan_semua(&app.pool, id).await?;
    admin::catat(
        &app.pool,
        sesi.pengguna_id,
        "KELUARKAN",
        &target.email,
        &format!("{jumlah} sesi"),
    )
    .await?;
    Ok(Json(JumlahDto { jumlah }))
}

/// POST /api/admin/pengguna/{id}/kirim-reset: kirim kode reset sandi ke email pengguna.
/// Admin tidak pernah melihat kodenya; hanya pemilik email yang bisa memakainya.
pub async fn kirim_reset(
    State(app): State<StateApp>,
    Admin(sesi): Admin,
    IdPath(id): IdPath<i64>,
) -> Result<StatusCode, TakarError> {
    let target = admin::satu_pengguna(&app.pool, id).await?;
    if !kirim_kode(&app, id, &target.email, kode_email::RESET).await? {
        return Err(TakarError::new(
            KodeError::TerlaluBanyak,
            "Kode baru saja dikirim. Tunggu satu menit sebelum minta lagi.",
        ));
    }
    admin::catat(
        &app.pool,
        sesi.pengguna_id,
        "KIRIM_RESET",
        &target.email,
        "",
    )
    .await?;
    Ok(StatusCode::NO_CONTENT)
}

/// GET /api/admin/galat?sumber=APP|SERVER
pub async fn daftar_galat(
    State(app): State<StateApp>,
    _: Admin,
    QueryMasuk(q): QueryMasuk<GalatQuery>,
) -> HasilApi<Vec<BarisGalat>> {
    let sumber = match q.sumber.as_deref() {
        None | Some("") => None,
        Some(s @ (galat::SUMBER_APP | galat::SUMBER_SERVER)) => Some(s),
        Some(_) => return Err(TakarError::validasi("Sumber harus APP atau SERVER")),
    };
    Ok(Json(galat::terbaru(&app.pool, sumber).await?))
}

/// DELETE /api/admin/galat: kosongkan laporan (setelah masalahnya dibereskan).
pub async fn bersihkan_galat(
    State(app): State<StateApp>,
    Admin(sesi): Admin,
) -> HasilApi<JumlahDto> {
    let jumlah = galat::bersihkan(&app.pool).await?;
    admin::catat(
        &app.pool,
        sesi.pengguna_id,
        "HAPUS_GALAT",
        "-",
        &format!("{jumlah} laporan"),
    )
    .await?;
    Ok(Json(JumlahDto { jumlah }))
}

/// GET /api/admin/log
pub async fn log(State(app): State<StateApp>, _: Admin) -> HasilApi<Vec<BarisLog>> {
    Ok(Json(admin::log_terbaru(&app.pool).await?))
}
