//! REST API (JSON) untuk aplikasi Flutter. Merangkai `db/` + `domain/` lalu mengembalikan DTO.
//!
//! Error selalu dikirim sebagai `{"kode": "...", "pesan": "..."}` dengan status HTTP yang sesuai.

pub mod bahan;
pub mod cadangan;
pub mod dashboard;
pub mod dto;
pub mod fase5;
pub mod harga;
pub mod kalkulasi;
pub mod pengaturan;
pub mod referensi;
pub mod resep;

use axum::extract::rejection::{JsonRejection, PathRejection, QueryRejection};
use axum::extract::{DefaultBodyLimit, FromRequest, FromRequestParts};
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use axum::routing::{get, post, put};
use axum::{Json, Router};
use sqlx::mysql::MySqlPool;

use crate::error::{KodeError, TakarError};

#[derive(Clone)]
pub struct StateApp {
    pub pool: MySqlPool,
    /// Usaha yang sedang dipakai. Nanti diganti hasil login.
    pub usaha_id: i64,
}

pub type HasilApi<T> = Result<Json<T>, TakarError>;

/// Ukuran maksimal berkas cadangan yang diterima (20 MB).
const BATAS_CADANGAN: usize = 20 * 1024 * 1024;

pub fn router(state: StateApp) -> Router {
    let api = Router::new()
        .route("/kesehatan", get(referensi::kesehatan))
        .route("/dashboard", get(dashboard::dashboard))
        .route("/referensi", get(referensi::referensi))
        .route(
            "/pengaturan",
            get(pengaturan::ambil).put(pengaturan::simpan),
        )
        .route(
            "/channel",
            get(pengaturan::daftar_channel).post(pengaturan::tambah_channel),
        )
        .route(
            "/channel/{id}",
            put(pengaturan::ubah_channel).delete(pengaturan::hapus_channel),
        )
        .route("/bahan", get(bahan::daftar).post(bahan::tambah))
        .route(
            "/bahan/{id}",
            get(bahan::ambil).put(bahan::ubah).delete(bahan::hapus),
        )
        .route("/bahan/harga-massal", post(bahan::harga_massal))
        .route("/bahan/{id}/riwayat", get(bahan::riwayat))
        .route("/resep", get(resep::daftar).post(resep::tambah))
        .route(
            "/resep/{id}",
            get(resep::ambil).put(resep::ubah).delete(resep::hapus),
        )
        .route("/resep/{id}/hpp", get(kalkulasi::hpp_resep))
        .route("/resep/{id}/harga", get(harga::harga_resep))
        .route("/resep/{id}/harga-jual", put(harga::simpan_harga_jual))
        .route("/resep/{id}/bep", get(fase5::bep_resep))
        .route("/simulasi", get(fase5::simulasi))
        .route("/hitung/hpp-draf", post(kalkulasi::hpp_draf))
        .route(
            "/cadangan",
            get(cadangan::ekspor)
                .post(cadangan::pulihkan)
                .layer(DefaultBodyLimit::max(BATAS_CADANGAN)),
        );

    Router::new()
        .nest("/api", api)
        .fallback(tidak_dikenal)
        .with_state(state)
}

async fn tidak_dikenal() -> TakarError {
    TakarError::tidak_ditemukan("Alamat API tidak dikenal")
}

impl IntoResponse for TakarError {
    fn into_response(self) -> Response {
        let status = match self.kode {
            KodeError::Validasi
            | KodeError::SatuanTidakDikenal
            | KodeError::SatuanTidakCocok
            | KodeError::MarginKomisiTerlaluBesar
            | KodeError::SiklusResep => StatusCode::UNPROCESSABLE_ENTITY,
            KodeError::TidakDitemukan => StatusCode::NOT_FOUND,
            KodeError::NamaSudahAda | KodeError::MasihDipakai => StatusCode::CONFLICT,
            KodeError::Database => StatusCode::INTERNAL_SERVER_ERROR,
        };
        (status, Json(self)).into_response()
    }
}

/// Seperti `Json`, tapi kalau body-nya rusak, error-nya tetap berformat `TakarError`.
#[derive(FromRequest)]
#[from_request(via(Json), rejection(TakarError))]
pub struct JsonMasuk<T>(pub T);

impl From<JsonRejection> for TakarError {
    fn from(r: JsonRejection) -> Self {
        TakarError::validasi(format!("Data yang dikirim tidak valid ({})", r.body_text()))
    }
}

/// Seperti `Path`, tapi kalau id-nya bukan angka, error-nya tetap berformat `TakarError`.
#[derive(FromRequestParts)]
#[from_request(via(axum::extract::Path), rejection(TakarError))]
pub struct IdPath<T>(pub T);

impl From<PathRejection> for TakarError {
    fn from(_: PathRejection) -> Self {
        TakarError::validasi("Alamat tidak valid: id harus berupa angka")
    }
}

/// Seperti `Query`, tapi kalau parameternya rusak, error-nya tetap berformat `TakarError`.
#[derive(FromRequestParts)]
#[from_request(via(axum::extract::Query), rejection(TakarError))]
pub struct QueryMasuk<T>(pub T);

impl From<QueryRejection> for TakarError {
    fn from(_: QueryRejection) -> Self {
        TakarError::validasi("Parameter alamat tidak valid")
    }
}
