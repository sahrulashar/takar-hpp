//! Endpoint resep.

use axum::extract::State;
use axum::http::StatusCode;
use axum::Json;
use rust_decimal::Decimal;

use crate::api::dto::{angka, InputResepDto, ResepDto, RingkasanResepDto};
use crate::api::{HasilApi, IdPath, JsonMasuk, StateApp};
use crate::db::{katalog, resep, usaha};
use crate::domain::angka::ke_rupiah;
use crate::domain::status::{status_resep, StatusMargin};
use crate::error::{Hasil, TakarError};

/// GET /api/resep: daftar resep beserta HPP per porsi & status margin (jual langsung).
pub async fn daftar(State(app): State<StateApp>) -> HasilApi<Vec<RingkasanResepDto>> {
    Ok(Json(ringkasan_semua(&app).await?))
}

/// Ringkasan semua resep (dipakai daftar resep & dashboard).
pub(crate) async fn ringkasan_semua(app: &StateApp) -> Hasil<Vec<RingkasanResepDto>> {
    let semua = resep::daftar(&app.pool, app.usaha_id).await?;
    let katalog = katalog::muat(&app.pool, app.usaha_id).await?;
    let target = usaha::ambil_pengaturan(&app.pool, app.usaha_id)
        .await?
        .target_margin_persen;

    let mut hasil = Vec::with_capacity(semua.len());
    for r in semua {
        let (hpp_per_porsi, status, galat) = match katalog.hitung_hpp(r.id) {
            Ok(rincian) => {
                let harga = r.harga_jual.map(Decimal::from);
                let status = status_resep(harga, rincian.hpp_per_porsi, Decimal::ZERO, target)?;
                (Some(ke_rupiah(rincian.hpp_per_porsi)?), status, None)
            }
            Err(e) => (None, StatusMargin::BelumAdaHarga, Some(e.pesan)),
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
            galat,
        });
    }
    Ok(hasil)
}

/// GET /api/resep/{id}
pub async fn ambil(State(app): State<StateApp>, IdPath(id): IdPath<i64>) -> HasilApi<ResepDto> {
    let r = resep::ambil(&app.pool, app.usaha_id, id).await?;
    Ok(Json(ResepDto::from(&r)))
}

/// POST /api/resep
pub async fn tambah(
    State(app): State<StateApp>,
    JsonMasuk(dto): JsonMasuk<InputResepDto>,
) -> Result<(StatusCode, Json<ResepDto>), TakarError> {
    let id = resep::simpan(&app.pool, app.usaha_id, None, &dto.try_into()?).await?;
    let r = resep::ambil(&app.pool, app.usaha_id, id).await?;
    Ok((StatusCode::CREATED, Json(ResepDto::from(&r))))
}

/// PUT /api/resep/{id}
pub async fn ubah(
    State(app): State<StateApp>,
    IdPath(id): IdPath<i64>,
    JsonMasuk(dto): JsonMasuk<InputResepDto>,
) -> HasilApi<ResepDto> {
    resep::simpan(&app.pool, app.usaha_id, Some(id), &dto.try_into()?).await?;
    let r = resep::ambil(&app.pool, app.usaha_id, id).await?;
    Ok(Json(ResepDto::from(&r)))
}

/// DELETE /api/resep/{id}
pub async fn hapus(
    State(app): State<StateApp>,
    IdPath(id): IdPath<i64>,
) -> Result<StatusCode, TakarError> {
    resep::hapus(&app.pool, app.usaha_id, id).await?;
    Ok(StatusCode::NO_CONTENT)
}
