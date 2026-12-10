//! Endpoint perhitungan HPP.

use axum::extract::State;
use axum::Json;
use rust_decimal::Decimal;

use crate::api::dto::{HitungDrafDto, HppDrafDto, RincianHppDto};
use crate::api::{HasilApi, IdPath, JsonMasuk, StateApp, Sesi};
use crate::db::{katalog, usaha};
use crate::domain::angka::ke_persen;
use crate::domain::harga::{analisis_harga, validasi_margin};
use crate::domain::status::status_dari_margin;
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
/// Ikut dikirim margin & status jual langsung (sama seperti daftar resep) bila
/// harga jual diisi.
pub async fn hpp_draf(
    State(app): State<StateApp>, sesi: Sesi,
    JsonMasuk(dto): JsonMasuk<HitungDrafDto>,
) -> HasilApi<HppDrafDto> {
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

    let target = usaha::ambil_pengaturan(&app.pool, sesi.usaha_id)
        .await?
        .target_margin_persen;
    validasi_margin(target)?;
    let margin = input
        .harga_jual
        .map(|h| analisis_harga(Decimal::from(h), rincian.hpp_per_porsi, Decimal::ZERO))
        .transpose()?
        .map(|a| a.margin_aktual_persen);
    Ok(Json(HppDrafDto {
        rincian: RincianHppDto::try_from(&rincian)?,
        status: status_dari_margin(margin, target),
        margin_aktual_persen: margin.map(ke_persen),
    }))
}
