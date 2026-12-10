//! Endpoint resep.

use axum::extract::State;
use axum::http::StatusCode;
use axum::Json;
use rust_decimal::Decimal;

use crate::api::dto::{angka, InputResepDto, ResepDto, RingkasanResepDto};
use crate::api::{HasilApi, IdPath, JsonMasuk, StateApp, Sesi};
use crate::db::{katalog, resep, usaha};
use crate::domain::angka::{ke_persen, ke_rupiah};
use crate::domain::harga::{analisis_harga, validasi_margin};
use crate::domain::status::{status_dari_margin, StatusMargin};
use crate::error::{Hasil, TakarError};

/// GET /api/resep: daftar resep beserta HPP per porsi & status margin (jual langsung).
pub async fn daftar(State(app): State<StateApp>, sesi: Sesi) -> HasilApi<Vec<RingkasanResepDto>> {
    Ok(Json(ringkasan_semua(&app, &sesi).await?))
}

/// Ringkasan semua resep (dipakai daftar resep & dashboard).
pub(crate) async fn ringkasan_semua(app: &StateApp, sesi: &Sesi) -> Hasil<Vec<RingkasanResepDto>> {
    let semua = resep::daftar(&app.pool, sesi.usaha_id).await?;
    let katalog = katalog::muat(&app.pool, sesi.usaha_id).await?;
    let target = usaha::ambil_pengaturan(&app.pool, sesi.usaha_id)
        .await?
        .target_margin_persen;
    validasi_margin(target)?;

    let mut hasil = Vec::with_capacity(semua.len());
    for r in semua {
        let (hpp_per_porsi, status, margin, galat) = match katalog.hitung_hpp(r.id) {
            Ok(rincian) => {
                let hpp = rincian.hpp_per_porsi;
                let margin = r
                    .harga_jual
                    .map(|h| analisis_harga(Decimal::from(h), hpp, Decimal::ZERO))
                    .transpose()?
                    .map(|a| a.margin_aktual_persen);
                let status = status_dari_margin(margin, target);
                (Some(ke_rupiah(hpp)?), status, margin.map(ke_persen), None)
            }
            Err(e) => (None, StatusMargin::BelumAdaHarga, None, Some(e.pesan)),
        };
        hasil.push(RingkasanResepDto {
            id: r.id,
            nama: r.nama,
            kategori: r.kategori,
            hasil_jumlah: angka(r.hasil_jumlah),
            hasil_satuan: r.hasil_satuan,
            harga_jual: r.harga_jual,
            hpp_per_porsi,
            status,
            margin_aktual_persen: margin,
            galat,
        });
    }
    Ok(hasil)
}

/// GET /api/resep/{id}
pub async fn ambil(State(app): State<StateApp>, sesi: Sesi, IdPath(id): IdPath<i64>) -> HasilApi<ResepDto> {
    let r = resep::ambil(&app.pool, sesi.usaha_id, id).await?;
    Ok(Json(ResepDto::from(&r)))
}

/// POST /api/resep
pub async fn tambah(
    State(app): State<StateApp>, sesi: Sesi,
    JsonMasuk(dto): JsonMasuk<InputResepDto>,
) -> Result<(StatusCode, Json<ResepDto>), TakarError> {
    let id = resep::simpan(&app.pool, sesi.usaha_id, None, &dto.try_into()?).await?;
    let r = resep::ambil(&app.pool, sesi.usaha_id, id).await?;
    Ok((StatusCode::CREATED, Json(ResepDto::from(&r))))
}

/// PUT /api/resep/{id}
pub async fn ubah(
    State(app): State<StateApp>, sesi: Sesi,
    IdPath(id): IdPath<i64>,
    JsonMasuk(dto): JsonMasuk<InputResepDto>,
) -> HasilApi<ResepDto> {
    resep::simpan(&app.pool, sesi.usaha_id, Some(id), &dto.try_into()?).await?;
    let r = resep::ambil(&app.pool, sesi.usaha_id, id).await?;
    Ok(Json(ResepDto::from(&r)))
}

/// DELETE /api/resep/{id}
pub async fn hapus(
    State(app): State<StateApp>, sesi: Sesi,
    IdPath(id): IdPath<i64>,
) -> Result<StatusCode, TakarError> {
    resep::hapus(&app.pool, sesi.usaha_id, id).await?;
    Ok(StatusCode::NO_CONTENT)
}
