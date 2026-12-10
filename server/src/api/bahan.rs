//! Endpoint bahan & riwayat harga.

use axum::extract::State;
use axum::http::StatusCode;
use axum::Json;

use crate::api::dto::{
    BahanDto, DampakResepDto, HasilHargaMassalDto, InputBahanDto, InputHargaMassalDto,
    RiwayatHargaDto,
};
use crate::domain::paket;
use crate::api::{HasilApi, IdPath, JsonMasuk, StateApp, Sesi};
use crate::db::{bahan, katalog, resep, usaha};
use crate::domain::simulasi::bandingkan_katalog;
use crate::error::TakarError;

/// GET /api/bahan
pub async fn daftar(State(app): State<StateApp>, sesi: Sesi) -> HasilApi<Vec<BahanDto>> {
    let semua = bahan::daftar(&app.pool, sesi.usaha_id).await?;
    Ok(Json(semua.iter().map(BahanDto::from).collect()))
}

/// GET /api/bahan/{id}
pub async fn ambil(State(app): State<StateApp>, sesi: Sesi, IdPath(id): IdPath<i64>) -> HasilApi<BahanDto> {
    let b = bahan::ambil(&app.pool, sesi.usaha_id, id).await?;
    Ok(Json(BahanDto::from(&b)))
}

/// POST /api/bahan
pub async fn tambah(
    State(app): State<StateApp>, sesi: Sesi,
    JsonMasuk(dto): JsonMasuk<InputBahanDto>,
) -> Result<(StatusCode, Json<BahanDto>), TakarError> {
    let b = bahan::tambah(&app.pool, sesi.usaha_id, &dto.try_into()?).await?;
    Ok((StatusCode::CREATED, Json(BahanDto::from(&b))))
}

/// PUT /api/bahan/{id}
pub async fn ubah(
    State(app): State<StateApp>, sesi: Sesi,
    IdPath(id): IdPath<i64>,
    JsonMasuk(dto): JsonMasuk<InputBahanDto>,
) -> HasilApi<BahanDto> {
    let b = bahan::ubah(&app.pool, sesi.usaha_id, id, &dto.try_into()?).await?;
    Ok(Json(BahanDto::from(&b)))
}

/// DELETE /api/bahan/{id}
pub async fn hapus(
    State(app): State<StateApp>, sesi: Sesi,
    IdPath(id): IdPath<i64>,
) -> Result<StatusCode, TakarError> {
    bahan::hapus(&app.pool, sesi.usaha_id, id).await?;
    Ok(StatusCode::NO_CONTENT)
}

/// GET /api/bahan/{id}/riwayat
pub async fn riwayat(
    State(app): State<StateApp>, sesi: Sesi,
    IdPath(id): IdPath<i64>,
) -> HasilApi<Vec<RiwayatHargaDto>> {
    let pro = usaha::pro_aktif(&mut *app.pool.acquire().await?, sesi.usaha_id, false).await?;
    let r = bahan::riwayat_terbatas(&app.pool, sesi.usaha_id, id, paket::hari_riwayat(pro)).await?;
    Ok(Json(r.iter().map(RiwayatHargaDto::from).collect()))
}

/// POST /api/bahan/harga-massal: "Update harga pasar hari ini".
///
/// Semua harga disimpan dalam satu transaksi. Hasilnya daftar resep yang HPP-nya berubah,
/// lengkap dengan status sebelum & sesudah. Dengan `pratinjau`, transaksinya dibatalkan
/// sehingga hanya dampaknya yang dihitung (untuk "N resep ikut terdampak" sebelum simpan).
pub async fn harga_massal(
    State(app): State<StateApp>, sesi: Sesi,
    JsonMasuk(dto): JsonMasuk<InputHargaMassalDto>,
) -> HasilApi<HasilHargaMassalDto> {
    let target = usaha::ambil_pengaturan(&app.pool, sesi.usaha_id)
        .await?
        .target_margin_persen;
    let perubahan: Vec<(i64, i64)> = dto
        .perubahan
        .iter()
        .map(|p| (p.bahan_id, p.harga_beli))
        .collect();

    let mut tx = app.pool.begin().await?;
    let lama = katalog::muat_di(&mut tx, sesi.usaha_id).await?;
    let jumlah_diubah = bahan::ubah_harga_massal(&mut tx, sesi.usaha_id, &perubahan).await?;
    let baru = katalog::muat_di(&mut tx, sesi.usaha_id).await?;
    if dto.pratinjau {
        tx.rollback().await?;
    } else {
        tx.commit().await?;
    }

    let kategori = resep::peta_kategori(&app.pool, sesi.usaha_id).await?;
    let resep = bandingkan_katalog(&lama, &baru, target)?
        .iter()
        .map(|d| DampakResepDto::dari(d, &kategori))
        .collect::<Result<_, _>>()?;
    Ok(Json(HasilHargaMassalDto {
        jumlah_diubah,
        resep,
    }))
}
