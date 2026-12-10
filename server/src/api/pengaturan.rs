//! Endpoint pengaturan usaha & channel jual.

use axum::extract::State;
use axum::http::StatusCode;
use axum::Json;

use crate::api::dto::{ChannelDto, InputChannelDto, PengaturanDto};
use crate::api::{HasilApi, IdPath, JsonMasuk, StateApp, Sesi};
use crate::db::{channel, usaha};
use crate::domain::angka::dari_f64;
use crate::error::TakarError;

/// GET /api/pengaturan
pub async fn ambil(State(app): State<StateApp>, sesi: Sesi) -> HasilApi<PengaturanDto> {
    let p = usaha::ambil_pengaturan(&app.pool, sesi.usaha_id).await?;
    Ok(Json(PengaturanDto::from(&p)))
}

/// PUT /api/pengaturan
pub async fn simpan(
    State(app): State<StateApp>, sesi: Sesi,
    JsonMasuk(dto): JsonMasuk<PengaturanDto>,
) -> HasilApi<PengaturanDto> {
    let p = usaha::simpan_pengaturan(&app.pool, sesi.usaha_id, &dto.try_into()?).await?;
    Ok(Json(PengaturanDto::from(&p)))
}

/// GET /api/channel
pub async fn daftar_channel(State(app): State<StateApp>, sesi: Sesi) -> HasilApi<Vec<ChannelDto>> {
    let semua = channel::daftar(&app.pool, sesi.usaha_id).await?;
    Ok(Json(semua.iter().map(ChannelDto::from).collect()))
}

/// POST /api/channel
pub async fn tambah_channel(
    State(app): State<StateApp>, sesi: Sesi,
    JsonMasuk(dto): JsonMasuk<InputChannelDto>,
) -> Result<(StatusCode, Json<ChannelDto>), TakarError> {
    let komisi = dari_f64(dto.komisi_persen, "Komisi")?;
    let c = channel::tambah(&app.pool, sesi.usaha_id, &dto.nama, komisi).await?;
    Ok((StatusCode::CREATED, Json(ChannelDto::from(&c))))
}

/// PUT /api/channel/{id}
pub async fn ubah_channel(
    State(app): State<StateApp>, sesi: Sesi,
    IdPath(id): IdPath<i64>,
    JsonMasuk(dto): JsonMasuk<InputChannelDto>,
) -> HasilApi<ChannelDto> {
    let komisi = dari_f64(dto.komisi_persen, "Komisi")?;
    let c = channel::ubah(&app.pool, sesi.usaha_id, id, &dto.nama, komisi).await?;
    Ok(Json(ChannelDto::from(&c)))
}

/// DELETE /api/channel/{id}
pub async fn hapus_channel(
    State(app): State<StateApp>, sesi: Sesi,
    IdPath(id): IdPath<i64>,
) -> Result<StatusCode, TakarError> {
    channel::hapus(&app.pool, sesi.usaha_id, id).await?;
    Ok(StatusCode::NO_CONTENT)
}
