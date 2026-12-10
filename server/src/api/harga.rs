//! Endpoint harga jual: analisis margin & harga saran per channel (bagian 7.4–7.5 prompt).

use axum::extract::State;
use axum::Json;
use rust_decimal::Decimal;

use crate::api::dto::{
    angka, AnalisisHargaDto, HargaChannelDto, HargaResepDto, InputHargaJualDto, ParamHargaDto,
};
use crate::api::{HasilApi, IdPath, JsonMasuk, QueryMasuk, StateApp, Sesi};
use crate::db::{channel, katalog, resep, usaha};
use crate::domain::angka::{ke_persen, ke_rupiah};
use crate::domain::harga::{analisis_harga, harga_saran};
use crate::domain::status::status_dari_margin;
use crate::error::{Hasil, TakarError};

/// GET /api/resep/{id}/harga?harga_jual=N
///
/// Tanpa `harga_jual`, yang dianalisis adalah harga jual tersimpan. Dengan `harga_jual`,
/// hasilnya pratinjau saja (tidak menyimpan apa pun), untuk dihitung ulang saat mengetik.
pub async fn harga_resep(
    State(app): State<StateApp>, sesi: Sesi,
    IdPath(id): IdPath<i64>,
    QueryMasuk(param): QueryMasuk<ParamHargaDto>,
) -> HasilApi<HargaResepDto> {
    Ok(Json(susun(&app, &sesi, id, param.harga_jual).await?))
}

/// PUT /api/resep/{id}/harga-jual: simpan harga jual saja, lalu kirim analisis terbarunya.
pub async fn simpan_harga_jual(
    State(app): State<StateApp>, sesi: Sesi,
    IdPath(id): IdPath<i64>,
    JsonMasuk(dto): JsonMasuk<InputHargaJualDto>,
) -> HasilApi<HargaResepDto> {
    resep::ubah_harga_jual(&app.pool, sesi.usaha_id, id, dto.harga_jual).await?;
    Ok(Json(susun(&app, &sesi, id, None).await?))
}

async fn susun(app: &StateApp, sesi: &Sesi, id: i64, pratinjau: Option<i64>) -> Hasil<HargaResepDto> {
    let data = resep::ambil(&app.pool, sesi.usaha_id, id).await?;
    let pengaturan = usaha::ambil_pengaturan(&app.pool, sesi.usaha_id).await?;
    let semua_channel = channel::daftar(&app.pool, sesi.usaha_id).await?;
    let hpp = katalog::muat(&app.pool, sesi.usaha_id)
        .await?
        .hitung_hpp(id)?
        .hpp_per_porsi;
    let target = pengaturan.target_margin_persen;

    let harga_jual = match pratinjau {
        Some(h) if h <= 0 => return Err(TakarError::validasi("Harga jual harus lebih dari 0")),
        Some(h) => Some(h),
        None => data.info.harga_jual,
    };
    let analisis = harga_jual
        .map(|h| analisis_harga(Decimal::from(h), hpp, Decimal::ZERO))
        .transpose()?;
    let status = status_dari_margin(analisis.as_ref().map(|a| a.margin_aktual_persen), target);

    let mut daftar_channel = Vec::with_capacity(semua_channel.len());
    for c in &semua_channel {
        let (harga, untung, galat) =
            match harga_saran(hpp, target, c.komisi_persen, pengaturan.pembulatan) {
                Ok(saran) => {
                    let untung = analisis_harga(saran, hpp, c.komisi_persen)
                        .ok()
                        .map(|a| ke_rupiah(a.untung_per_porsi))
                        .transpose()?;
                    (Some(ke_rupiah(saran)?), untung, None)
                }
                Err(e) => (None, None, Some(e.pesan)),
            };
        daftar_channel.push(HargaChannelDto {
            id: c.id,
            nama: c.nama.clone(),
            komisi_persen: ke_persen(c.komisi_persen),
            bawaan: c.bawaan,
            harga_saran: harga,
            untung_per_porsi: untung,
            galat,
        });
    }

    Ok(HargaResepDto {
        resep_id: id,
        nama: data.info.nama.clone(),
        hasil_jumlah: angka(data.info.hasil_jumlah),
        hasil_satuan: data.info.hasil_satuan.clone(),
        hpp_per_porsi: ke_rupiah(hpp)?,
        target_margin_persen: ke_persen(target),
        pembulatan: pengaturan.pembulatan.angka(),
        harga_jual,
        harga_jual_tersimpan: data.info.harga_jual,
        analisis: analisis
            .as_ref()
            .map(AnalisisHargaDto::try_from)
            .transpose()?,
        status,
        channel: daftar_channel,
    })
}
