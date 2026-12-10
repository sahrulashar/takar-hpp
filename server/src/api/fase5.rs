//! Balik modal / BEP (bagian 7.6 prompt) dan simulasi perubahan harga bahan (7.7).

use axum::extract::State;
use axum::Json;
use rust_decimal::Decimal;

use crate::api::dto::{
    BahanDto, BepDto, DampakResepDto, ParamBepDto, ParamSimulasiDto, SimulasiDto, StatusBep,
};
use crate::api::{HasilApi, IdPath, QueryMasuk, StateApp, Sesi};
use crate::db::{bahan, katalog, resep, usaha};
use crate::domain::angka::{dari_f64, ke_persen, ke_rupiah};
use crate::domain::bep::{hitung_bep, HasilBep, HARI_BUKA_DEFAULT};
use crate::domain::simulasi::simulasi_perubahan_harga;
use crate::error::TakarError;

/// GET /api/resep/{id}/bep?biaya_tetap=N&hari_buka=N&harga_jual=N
///
/// Semua parameter opsional. Tidak menyimpan apa pun.
pub async fn bep_resep(
    State(app): State<StateApp>, sesi: Sesi,
    IdPath(id): IdPath<i64>,
    QueryMasuk(param): QueryMasuk<ParamBepDto>,
) -> HasilApi<BepDto> {
    let data = resep::ambil(&app.pool, sesi.usaha_id, id).await?;
    let pengaturan = usaha::ambil_pengaturan(&app.pool, sesi.usaha_id).await?;
    let hpp = katalog::muat(&app.pool, sesi.usaha_id)
        .await?
        .hitung_hpp(id)?
        .hpp_per_porsi;

    let biaya_tetap = param.biaya_tetap.unwrap_or(pengaturan.biaya_tetap_bulanan);
    let hari_buka = param.hari_buka.unwrap_or(HARI_BUKA_DEFAULT);
    let harga_jual = match param.harga_jual {
        Some(h) if h <= 0 => return Err(TakarError::validasi("Harga jual harus lebih dari 0")),
        Some(h) => Some(h),
        None => data.info.harga_jual,
    };

    let mut dto = BepDto {
        resep_id: id,
        nama: data.info.nama.clone(),
        kategori: data.info.kategori.clone(),
        hasil_satuan: data.info.hasil_satuan.clone(),
        hpp_per_porsi: ke_rupiah(hpp)?,
        harga_jual,
        biaya_tetap_bulanan: biaya_tetap,
        hari_buka,
        status: StatusBep::BelumAdaHarga,
        kontribusi_per_porsi: None,
        porsi_per_bulan: None,
        porsi_per_hari: None,
        omzet_per_bulan: None,
    };
    let Some(harga) = harga_jual else {
        // Tetap validasi isian lain supaya kesalahan input langsung terlihat.
        hitung_bep(
            Decimal::from(biaya_tetap),
            Decimal::ONE,
            Decimal::ZERO,
            hari_buka,
        )?;
        return Ok(Json(dto));
    };

    match hitung_bep(
        Decimal::from(biaya_tetap),
        Decimal::from(harga),
        hpp,
        hari_buka,
    )? {
        HasilBep::TidakBalikModal {
            kontribusi_per_porsi,
        } => {
            dto.status = StatusBep::TidakBalikModal;
            dto.kontribusi_per_porsi = Some(ke_rupiah(kontribusi_per_porsi)?);
        }
        HasilBep::BalikModal {
            kontribusi_per_porsi,
            porsi_per_bulan,
            rupiah_per_bulan,
            porsi_per_hari,
        } => {
            dto.status = StatusBep::BalikModal;
            dto.kontribusi_per_porsi = Some(ke_rupiah(kontribusi_per_porsi)?);
            dto.porsi_per_bulan = Some(porsi_per_bulan);
            dto.porsi_per_hari = Some(porsi_per_hari);
            dto.omzet_per_bulan = Some(ke_rupiah(rupiah_per_bulan)?);
        }
    }
    Ok(Json(dto))
}

/// GET /api/simulasi?bahan_id=N&persen=P
///
/// Hanya menghitung di salinan katalog: data di database tidak berubah.
pub async fn simulasi(
    State(app): State<StateApp>, sesi: Sesi,
    QueryMasuk(param): QueryMasuk<ParamSimulasiDto>,
) -> HasilApi<SimulasiDto> {
    let persen = dari_f64(param.persen, "Persen perubahan")?;
    let data_bahan = bahan::ambil(&app.pool, sesi.usaha_id, param.bahan_id).await?;
    let target = usaha::ambil_pengaturan(&app.pool, sesi.usaha_id)
        .await?
        .target_margin_persen;
    let katalog = katalog::muat(&app.pool, sesi.usaha_id).await?;
    let dampak = simulasi_perubahan_harga(&katalog, param.bahan_id, persen, target)?;
    let kategori = resep::peta_kategori(&app.pool, sesi.usaha_id).await?;

    let harga_baru = ke_rupiah(
        Decimal::from(data_bahan.harga_beli) * (Decimal::ONE + persen / Decimal::ONE_HUNDRED),
    )?;
    Ok(Json(SimulasiDto {
        bahan: BahanDto::from(&data_bahan),
        persen: ke_persen(persen),
        harga_baru,
        resep: dampak
            .iter()
            .map(|d| DampakResepDto::dari(d, &kategori))
            .collect::<Result<_, _>>()?,
    }))
}
