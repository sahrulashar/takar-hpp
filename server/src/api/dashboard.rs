//! Endpoint dashboard (bagian 8 prompt, layar 2).

use std::collections::BTreeMap;

use axum::extract::State;
use axum::Json;
use rust_decimal::Decimal;

use crate::api::dto::{BahanNaikDto, DashboardDto, ResepPerhatianDto};
use crate::api::resep::ringkasan_semua;
use crate::api::{HasilApi, StateApp, Sesi};
use crate::db::{bahan, katalog, usaha};
use crate::domain::angka::{dari_f64, ke_persen};
use crate::domain::status::StatusMargin;
use crate::domain::tren::{kenaikan_harga, TitikHarga};
use crate::error::Hasil;

/// Jendela "bahan yang harganya naik".
pub const HARI_TREN: i64 = 7;

/// GET /api/dashboard
pub async fn dashboard(State(app): State<StateApp>, sesi: Sesi) -> HasilApi<DashboardDto> {
    let pengaturan = usaha::ambil_pengaturan(&app.pool, sesi.usaha_id).await?;
    let resep = ringkasan_semua(&app, &sesi).await?;
    let jumlah_bahan = bahan::daftar(&app.pool, sesi.usaha_id).await?.len();
    let hitung = |s: StatusMargin| resep.iter().filter(|r| r.status == s).count();
    let margin: Vec<f64> = resep
        .iter()
        .filter_map(|r| r.margin_aktual_persen)
        .collect();

    let naik = bahan_naik(&app, &sesi).await?;
    let katalog = katalog::muat(&app.pool, sesi.usaha_id).await?;
    // Urutan `naik` sudah dari kenaikan terbesar.
    let pemakai: Vec<(String, Decimal, Vec<i64>)> = naik
        .iter()
        .map(|(persen, b)| {
            (
                b.nama.clone(),
                *persen,
                katalog.resep_memakai_bahan(b.bahan_id),
            )
        })
        .collect();

    let mut perlu_perhatian: Vec<_> = resep
        .iter()
        .filter(|r| matches!(r.status, StatusMargin::Rugi | StatusMargin::Tipis))
        .map(|r| ResepPerhatianDto {
            alasan: alasan(r.id, &pemakai),
            resep: r.clone(),
        })
        .collect();
    // RUGI dulu, lalu TIPIS; urutan nama tetap (sort stabil)
    perlu_perhatian.sort_by_key(|r| r.resep.status != StatusMargin::Rugi);

    Ok(Json(DashboardDto {
        nama_usaha: pengaturan.nama_usaha,
        jumlah_bahan,
        jumlah_resep: resep.len(),
        jumlah_aman: hitung(StatusMargin::Aman),
        jumlah_tipis: hitung(StatusMargin::Tipis),
        jumlah_rugi: hitung(StatusMargin::Rugi),
        jumlah_belum_ada_harga: hitung(StatusMargin::BelumAdaHarga),
        target_margin_persen: ke_persen(pengaturan.target_margin_persen),
        margin_rata_rata_persen: rata_rata(&margin)?,
        contoh_margin: contoh(&margin, 5),
        perlu_perhatian,
        bahan_naik: naik.into_iter().map(|(_, b)| b).collect(),
    }))
}

/// "Mentega naik 25%": bahan pertama di `naik` (urut kenaikan terbesar) yang dipakai resep.
fn alasan(resep_id: i64, naik: &[(String, Decimal, Vec<i64>)]) -> Option<String> {
    naik.iter()
        .find(|(_, _, pemakai)| pemakai.contains(&resep_id))
        .map(|(nama, persen, _)| format!("{nama} naik {}%", persen.round_dp(0).normalize()))
}

/// Rata-rata sederhana margin (persen, 2 desimal), dihitung dengan `Decimal`.
fn rata_rata(margin: &[f64]) -> Hasil<Option<f64>> {
    if margin.is_empty() {
        return Ok(None);
    }
    let mut jumlah = Decimal::ZERO;
    for m in margin {
        jumlah += dari_f64(*m, "Margin")?;
    }
    Ok(Some(ke_persen(jumlah / Decimal::from(margin.len()))))
}

/// Maksimal `n` margin, urut naik, diambil merata dari yang terendah sampai tertinggi.
fn contoh(margin: &[f64], n: usize) -> Vec<f64> {
    let mut urut = margin.to_vec();
    urut.sort_by(|a, b| a.total_cmp(b));
    if urut.len() <= n {
        return urut;
    }
    (0..n)
        .map(|i| urut[i * (urut.len() - 1) / (n - 1)])
        .collect()
}

/// Bahan yang naik beserta persen kenaikannya, terbesar dulu.
async fn bahan_naik(app: &StateApp, sesi: &Sesi) -> Hasil<Vec<(Decimal, BahanNaikDto)>> {
    let riwayat = bahan::riwayat_usaha(&app.pool, sesi.usaha_id, HARI_TREN).await?;
    let mut per_bahan: BTreeMap<i64, (String, String, Vec<TitikHarga>)> = BTreeMap::new();
    for r in riwayat {
        let titik = TitikHarga {
            harga_beli: Decimal::from(r.harga_beli),
            jumlah_beli: r.jumlah_beli,
            satuan_beli: r.satuan_beli.parse()?,
            dalam_jendela: r.dalam_jendela != 0,
        };
        per_bahan
            .entry(r.bahan_id)
            .or_insert_with(|| (r.nama, r.kategori, Vec::new()))
            .2
            .push(titik);
    }
    let mut hasil = Vec::new();
    for (id, (nama, kategori, titik)) in &per_bahan {
        if let Some(k) = kenaikan_harga(titik) {
            hasil.push((k.persen, BahanNaikDto::dari(*id, nama, kategori, &k)?));
        }
    }
    hasil.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.nama.cmp(&b.1.nama)));
    Ok(hasil)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn alasan_pakai_bahan_naik_terbesar() {
        use rust_decimal_macros::dec;
        let naik = vec![
            ("Mentega".to_string(), dec!(25.00), vec![1, 3]),
            ("Telur".to_string(), dec!(6.40), vec![1, 2]),
        ];
        assert_eq!(alasan(1, &naik).as_deref(), Some("Mentega naik 25%"));
        assert_eq!(alasan(2, &naik).as_deref(), Some("Telur naik 6%"));
        assert_eq!(alasan(9, &naik), None);
    }

    #[test]
    fn rata_rata_dan_contoh_margin() {
        assert_eq!(rata_rata(&[]).unwrap(), None);
        assert_eq!(rata_rata(&[40.33, 36.23]).unwrap(), Some(38.28));
        assert_eq!(rata_rata(&[10.0, 10.0, 11.0]).unwrap(), Some(10.33));
        assert_eq!(contoh(&[30.0, 10.0, 20.0], 5), vec![10.0, 20.0, 30.0]);
        let banyak: Vec<f64> = (0..9).map(|i| i as f64).rev().collect();
        assert_eq!(contoh(&banyak, 5), vec![0.0, 2.0, 4.0, 6.0, 8.0]);
    }
}
