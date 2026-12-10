//! Backup & restore: seluruh data usaha sebagai satu berkas JSON.

use axum::extract::State;
use axum::Json;

use crate::api::{HasilApi, JsonMasuk, StateApp};
use crate::db::cadangan::{self, Cadangan, Ringkasan};

/// GET /api/cadangan: isi berkas cadangan.
pub async fn ekspor(State(app): State<StateApp>) -> HasilApi<Cadangan> {
    Ok(Json(cadangan::ekspor(&app.pool, app.usaha_id).await?))
}

/// POST /api/cadangan: ganti seluruh data dengan isi berkas.
pub async fn pulihkan(
    State(app): State<StateApp>,
    JsonMasuk(isi): JsonMasuk<Cadangan>,
) -> HasilApi<Ringkasan> {
    Ok(Json(
        cadangan::pulihkan(&app.pool, app.usaha_id, &isi).await?,
    ))
}
