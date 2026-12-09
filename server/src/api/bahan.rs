//! Endpoint bahan & riwayat harga.

use axum::extract::State;
use axum::http::StatusCode;
use axum::Json;

use crate::api::dto::{BahanDto, InputBahanDto, RiwayatHargaDto};
use crate::api::{HasilApi, IdPath, JsonMasuk, StateApp};
use crate::db::bahan;
use crate::error::TakarError;

/// GET /api/bahan
pub async fn daftar(State(app): State<StateApp>) -> HasilApi<Vec<BahanDto>> {
    let semua = bahan::daftar(&app.pool, app.usaha_id).await?;
    Ok(Json(semua.iter().map(BahanDto::from).collect()))
}

/// GET /api/bahan/{id}
pub async fn ambil(State(app): State<StateApp>, IdPath(id): IdPath<i64>) -> HasilApi<BahanDto> {
    let b = bahan::ambil(&app.pool, app.usaha_id, id).await?;
    Ok(Json(BahanDto::from(&b)))
}

/// POST /api/bahan
pub async fn tambah(
    State(app): State<StateApp>,
    JsonMasuk(dto): JsonMasuk<InputBahanDto>,
) -> Result<(StatusCode, Json<BahanDto>), TakarError> {
    let b = bahan::tambah(&app.pool, app.usaha_id, &dto.try_into()?).await?;
    Ok((StatusCode::CREATED, Json(BahanDto::from(&b))))
}

/// PUT /api/bahan/{id}
pub async fn ubah(
    State(app): State<StateApp>,
    IdPath(id): IdPath<i64>,
    JsonMasuk(dto): JsonMasuk<InputBahanDto>,
) -> HasilApi<BahanDto> {
    let b = bahan::ubah(&app.pool, app.usaha_id, id, &dto.try_into()?).await?;
    Ok(Json(BahanDto::from(&b)))
}

/// DELETE /api/bahan/{id}
pub async fn hapus(
    State(app): State<StateApp>,
    IdPath(id): IdPath<i64>,
) -> Result<StatusCode, TakarError> {
    bahan::hapus(&app.pool, app.usaha_id, id).await?;
    Ok(StatusCode::NO_CONTENT)
}

/// GET /api/bahan/{id}/riwayat
pub async fn riwayat(
    State(app): State<StateApp>,
    IdPath(id): IdPath<i64>,
) -> HasilApi<Vec<RiwayatHargaDto>> {
    let r = bahan::riwayat(&app.pool, app.usaha_id, id).await?;
    Ok(Json(r.iter().map(RiwayatHargaDto::from).collect()))
}
