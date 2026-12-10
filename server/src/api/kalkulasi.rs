//! Endpoint perhitungan HPP.

use axum::extract::State;
use axum::Json;

use crate::api::dto::{HitungDrafDto, RincianHppDto};
use crate::api::{HasilApi, IdPath, JsonMasuk, StateApp, Sesi};
use crate::db::katalog;
use crate::db::resep::{InputResep, ID_DRAF};

/// GET /api/resep/{id}/hpp
pub async fn hpp_resep(
    State(app): State<StateApp>, sesi: Sesi,
    IdPath(id): IdPath<i64>,
) -> HasilApi<RincianHppDto> {
    let katalog = katalog::muat(&app.pool, sesi.usaha_id).await?;
    let rincian = katalog.hitung_hpp(id)?;
    Ok(Json(RincianHppDto::try_from(&rincian)?))
}

/// POST /api/hitung/hpp-draf: HPP resep yang sedang diedit, tanpa menyimpan apa pun.
pub async fn hpp_draf(
    State(app): State<StateApp>, sesi: Sesi,
    JsonMasuk(dto): JsonMasuk<HitungDrafDto>,
) -> HasilApi<RincianHppDto> {
    let mut input: InputResep = dto.resep.try_into()?;
    // Saat mengetik, nama mungkin belum diisi: HPP tetap bisa dihitung.
    if input.nama.trim().is_empty() {
        input.nama = "Resep baru".into();
    }
    let id = dto.resep_id.unwrap_or(ID_DRAF);
    let mut katalog = katalog::muat(&app.pool, sesi.usaha_id).await?;
    katalog.tambah_resep(input.ke_domain(id));
    katalog.cek_siklus(id)?;
    let rincian = katalog.hitung_hpp(id)?;
    Ok(Json(RincianHppDto::try_from(&rincian)?))
}
