//! Backup & restore: seluruh data usaha sebagai satu berkas JSON.

use axum::extract::State;
use axum::Json;

use crate::api::{HasilApi, JsonMasuk, StateApp, Sesi};
use crate::db::cadangan::{self, Cadangan, Ringkasan};

/// GET /api/cadangan: isi berkas cadangan.
pub async fn ekspor(State(app): State<StateApp>, sesi: Sesi) -> HasilApi<Cadangan> {
    sesi.cek_kerja_berat(&app)?;
    Ok(Json(cadangan::ekspor(&app.pool, sesi.usaha_id).await?))
}

/// POST /api/cadangan: ganti seluruh data dengan isi berkas.
pub async fn pulihkan(
    State(app): State<StateApp>, sesi: Sesi,
    JsonMasuk(isi): JsonMasuk<Cadangan>,
) -> HasilApi<Ringkasan> {
    sesi.cek_kerja_berat(&app)?;
    Ok(Json(
        cadangan::pulihkan(&app.pool, sesi.usaha_id, &isi).await?,
    ))
}
