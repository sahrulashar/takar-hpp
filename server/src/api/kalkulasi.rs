//! Endpoint perhitungan HPP.

use axum::extract::State;
use axum::Json;
use rust_decimal::Decimal;

use crate::api::dto::{BiayaBahanDto, HitungDrafDto, HppDrafDto, InputBahanDto, RincianHppDto};
use crate::api::{HasilApi, IdPath, JsonMasuk, StateApp, Sesi};
use crate::db::{katalog, usaha};
use crate::domain::angka::{ke_desimal2, ke_persen};
use crate::domain::hpp::biaya_per_dasar;
use crate::domain::model::Bahan;
use crate::domain::satuan::Dimensi;
use crate::domain::harga::{analisis_harga, validasi_margin};
use crate::domain::status::status_dari_margin;
use crate::db::bahan::InputBahan;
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

/// POST /api/hitung/biaya-bahan: biaya per satuan dasar (per gram / ml / butir)
/// untuk isian form bahan, setelah susut. Tidak menyimpan apa pun.
pub async fn biaya_bahan(
    _sesi: Sesi,
    JsonMasuk(dto): JsonMasuk<InputBahanDto>,
) -> HasilApi<BiayaBahanDto> {
    let input: InputBahan = dto.try_into()?;
    let bahan = Bahan {
        id: 0,
        // Saat mengetik, nama mungkin belum diisi: biaya tetap bisa dihitung.
        nama: if input.nama.trim().is_empty() { "Bahan".into() } else { input.nama },
        harga_beli: Decimal::from(input.harga_beli),
        jumlah_beli: input.jumlah_beli,
        satuan_beli: input.satuan_beli,
        susut_persen: input.susut_persen,
    };
    let biaya = biaya_per_dasar(&bahan)?;
    let satuan = match input.satuan_beli.dimensi() {
        Dimensi::Berat => "gram",
        Dimensi::Volume => "ml",
        // Satuan hitungan tidak saling dikonversi: pakai satuan belinya.
        Dimensi::Jumlah => input.satuan_beli.kode(),
    };
    Ok(Json(BiayaBahanDto {
        biaya_per_satuan: ke_desimal2(biaya),
        satuan: satuan.into(),
    }))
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
