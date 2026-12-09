//! Endpoint dashboard (bagian 8 prompt, layar 2).

use std::collections::BTreeMap;

use axum::extract::State;
use axum::Json;
use rust_decimal::Decimal;

use crate::api::dto::{BahanNaikDto, DashboardDto};
use crate::api::resep::ringkasan_semua;
use crate::api::{HasilApi, StateApp};
use crate::db::{bahan, usaha};
use crate::domain::status::StatusMargin;
use crate::domain::tren::{kenaikan_harga, TitikHarga};
use crate::error::Hasil;

/// Jendela "bahan yang harganya naik".
pub const HARI_TREN: i64 = 7;

/// GET /api/dashboard
pub async fn dashboard(State(app): State<StateApp>) -> HasilApi<DashboardDto> {
    let pengaturan = usaha::ambil_pengaturan(&app.pool, app.usaha_id).await?;
    let resep = ringkasan_semua(&app).await?;
    let jumlah_bahan = bahan::daftar(&app.pool, app.usaha_id).await?.len();
    let hitung = |s: StatusMargin| resep.iter().filter(|r| r.status == s).count();

    let mut perlu_perhatian: Vec<_> = resep
        .iter()
        .filter(|r| matches!(r.status, StatusMargin::Rugi | StatusMargin::Tipis))
        .cloned()
        .collect();
    // RUGI dulu, lalu TIPIS; urutan nama tetap (sort stabil)
    perlu_perhatian.sort_by_key(|r| r.status != StatusMargin::Rugi);

    Ok(Json(DashboardDto {
        nama_usaha: pengaturan.nama_usaha,
        jumlah_bahan,
        jumlah_resep: resep.len(),
        jumlah_aman: hitung(StatusMargin::Aman),
        jumlah_tipis: hitung(StatusMargin::Tipis),
        jumlah_rugi: hitung(StatusMargin::Rugi),
        jumlah_belum_ada_harga: hitung(StatusMargin::BelumAdaHarga),
        perlu_perhatian,
        bahan_naik: bahan_naik(&app).await?,
    }))
}

async fn bahan_naik(app: &StateApp) -> Hasil<Vec<BahanNaikDto>> {
    let riwayat = bahan::riwayat_usaha(&app.pool, app.usaha_id, HARI_TREN).await?;
    let mut per_bahan: BTreeMap<i64, (String, Vec<TitikHarga>)> = BTreeMap::new();
    for r in riwayat {
        let titik = TitikHarga {
            harga_beli: Decimal::from(r.harga_beli),
            jumlah_beli: r.jumlah_beli,
            satuan_beli: r.satuan_beli.parse()?,
            dalam_jendela: r.dalam_jendela != 0,
        };
        per_bahan
            .entry(r.bahan_id)
            .or_insert_with(|| (r.nama, Vec::new()))
            .1
            .push(titik);
    }
    let mut hasil = Vec::new();
    for (id, (nama, titik)) in &per_bahan {
        if let Some(k) = kenaikan_harga(titik) {
            hasil.push((k.persen, BahanNaikDto::dari(*id, nama, &k)?));
        }
    }
    hasil.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.nama.cmp(&b.1.nama)));
    Ok(hasil.into_iter().map(|(_, b)| b).collect())
}
