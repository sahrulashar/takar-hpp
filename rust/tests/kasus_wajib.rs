//! Contoh kasus wajib (bagian 7.8 prompt): Nastar, tes susut, tes simulasi.
//! Angka diuji persis seperti yang akan tampil di aplikasi (rupiah bulat, persen 2 desimal).

use rust_decimal::Decimal;
use rust_decimal_macros::dec;

use rust_lib_takar::domain::angka::{ke_persen, ke_rupiah};
use rust_lib_takar::domain::bep::{hitung_bep, HasilBep, HARI_BUKA_DEFAULT};
use rust_lib_takar::domain::harga::{analisis_harga, harga_saran, Pembulatan};
use rust_lib_takar::domain::hpp::{biaya_per_dasar, Katalog};
use rust_lib_takar::domain::model::{Bahan, BasisBiaya, BiayaLain, ItemResep, Komponen, Resep};
use rust_lib_takar::domain::satuan::Satuan;
use rust_lib_takar::domain::simulasi::simulasi_perubahan_harga;
use rust_lib_takar::domain::status::{status_resep, StatusMargin};

const TEPUNG: i64 = 1;
const MENTEGA: i64 = 2;
const GULA_HALUS: i64 = 3;
const TELUR: i64 = 4;
const SELAI_NANAS: i64 = 5;
const NASTAR: i64 = 1;

const TARGET_MARGIN: Decimal = dec!(40);

fn bahan(id: i64, nama: &str, harga: Decimal, jumlah: Decimal, satuan: Satuan) -> Bahan {
    Bahan {
        id,
        nama: nama.into(),
        harga_beli: harga,
        jumlah_beli: jumlah,
        satuan_beli: satuan,
        susut_persen: Decimal::ZERO,
    }
}

fn pakai(bahan_id: i64, jumlah: Decimal, satuan: Satuan) -> ItemResep {
    ItemResep {
        komponen: Komponen::Bahan(bahan_id),
        jumlah,
        satuan,
    }
}

/// Resep Nastar — hasil 4 toples.
fn katalog_nastar() -> Katalog {
    let mut k = Katalog::new();
    k.tambah_bahan(bahan(
        TEPUNG,
        "Tepung terigu",
        dec!(14000),
        dec!(1),
        Satuan::Kilogram,
    ));
    k.tambah_bahan(bahan(
        MENTEGA,
        "Mentega",
        dec!(80000),
        dec!(1),
        Satuan::Kilogram,
    ));
    k.tambah_bahan(bahan(
        GULA_HALUS,
        "Gula halus",
        dec!(9000),
        dec!(500),
        Satuan::Gram,
    ));
    k.tambah_bahan(bahan(TELUR, "Telur", dec!(2000), dec!(1), Satuan::Butir));
    k.tambah_bahan(bahan(
        SELAI_NANAS,
        "Selai nanas",
        dec!(25000),
        dec!(500),
        Satuan::Gram,
    ));
    k.tambah_resep(Resep {
        id: NASTAR,
        nama: "Nastar".into(),
        hasil_jumlah: dec!(4),
        hasil_satuan: "toples".into(),
        harga_jual: Some(dec!(30500)),
        item: vec![
            pakai(TEPUNG, dec!(500), Satuan::Gram),
            pakai(MENTEGA, dec!(250), Satuan::Gram),
            pakai(GULA_HALUS, dec!(100), Satuan::Gram),
            pakai(TELUR, dec!(3), Satuan::Butir),
            pakai(SELAI_NANAS, dec!(300), Satuan::Gram),
        ],
        biaya_lain: vec![
            BiayaLain {
                nama: "Gas & listrik".into(),
                nominal: dec!(5000),
                basis: BasisBiaya::PerBatch,
            },
            BiayaLain {
                nama: "Toples + label".into(),
                nominal: dec!(4500),
                basis: BasisBiaya::PerPorsi,
            },
        ],
    });
    k
}

#[test]
fn nastar_biaya_tiap_bahan() {
    let h = katalog_nastar().hitung_hpp(NASTAR).unwrap();
    let biaya: Vec<(&str, Decimal)> = h
        .komponen
        .iter()
        .map(|c| (c.nama.as_str(), c.biaya))
        .collect();
    assert_eq!(
        biaya,
        vec![
            ("Tepung terigu", dec!(7000)),
            ("Mentega", dec!(20000)),
            ("Gula halus", dec!(1800)),
            ("Telur", dec!(6000)),
            ("Selai nanas", dec!(15000)),
            ("Gas & listrik", dec!(5000)),
            ("Toples + label", dec!(4500)),
        ]
    );
}

#[test]
fn nastar_hpp() {
    let h = katalog_nastar().hitung_hpp(NASTAR).unwrap();
    assert_eq!(ke_rupiah(h.total_bahan).unwrap(), 49_800);
    assert_eq!(ke_rupiah(h.hpp_batch).unwrap(), 54_800);
    // 54.800 / 4 + 4.500
    assert_eq!(ke_rupiah(h.hpp_per_porsi).unwrap(), 18_200);
}

#[test]
fn nastar_harga_saran() {
    let hpp = katalog_nastar().hitung_hpp(NASTAR).unwrap().hpp_per_porsi;
    // Jual langsung: 18.200 / 0,6 = 30.333,33 → 30.500
    let langsung = harga_saran(hpp, TARGET_MARGIN, dec!(0), Pembulatan::LimaRatusan).unwrap();
    assert_eq!(ke_rupiah(langsung).unwrap(), 30_500);
    // Margin 40% + komisi 20%: 18.200 / 0,4 = 45.500
    let ojol = harga_saran(hpp, TARGET_MARGIN, dec!(20), Pembulatan::LimaRatusan).unwrap();
    assert_eq!(ke_rupiah(ojol).unwrap(), 45_500);
}

#[test]
fn nastar_analisis_harga_jual() {
    let hpp = katalog_nastar().hitung_hpp(NASTAR).unwrap().hpp_per_porsi;
    let a = analisis_harga(dec!(30500), hpp, dec!(0)).unwrap();
    assert_eq!(ke_persen(a.food_cost_persen), 59.67);
    assert_eq!(ke_rupiah(a.untung_per_porsi).unwrap(), 12_300);
    assert_eq!(
        status_resep(Some(dec!(30500)), hpp, dec!(0), TARGET_MARGIN).unwrap(),
        StatusMargin::Aman
    );
}

#[test]
fn nastar_bep() {
    let hpp = katalog_nastar().hitung_hpp(NASTAR).unwrap().hpp_per_porsi;
    let h = hitung_bep(dec!(1500000), dec!(30500), hpp, HARI_BUKA_DEFAULT).unwrap();
    let HasilBep::BalikModal {
        porsi_per_bulan,
        rupiah_per_bulan,
        porsi_per_hari,
        ..
    } = h
    else {
        panic!("seharusnya bisa balik modal: {h:?}");
    };
    // 1.500.000 / 12.300 = 121,95 → 122 toples
    assert_eq!(porsi_per_bulan, 122);
    assert_eq!(ke_rupiah(rupiah_per_bulan).unwrap(), 3_721_000);
    // "±5 per hari"
    assert_eq!(porsi_per_hari, 5);
}

#[test]
fn tes_susut_cabai() {
    let mut cabai = bahan(9, "Cabai", dec!(40000), dec!(1), Satuan::Kilogram);
    cabai.susut_persen = dec!(10);
    // 40.000 / 900 = Rp44,44/g
    assert_eq!(biaya_per_dasar(&cabai).unwrap().round_dp(2), dec!(44.44));
}

#[test]
fn tes_simulasi_mentega_naik_25_persen() {
    let k = katalog_nastar();
    let dampak = simulasi_perubahan_harga(&k, MENTEGA, dec!(25), TARGET_MARGIN).unwrap();
    assert_eq!(dampak.len(), 1);
    let d = &dampak[0];
    assert_eq!(d.nama, "Nastar");
    assert_eq!(ke_rupiah(d.hpp_lama).unwrap(), 18_200);
    // Mentega 25.000 → (59.800 / 4) + 4.500 = 19.450
    assert_eq!(ke_rupiah(d.hpp_baru).unwrap(), 19_450);
    assert_eq!(ke_persen(d.margin_baru.unwrap()), 36.23);
    assert_eq!(d.status_lama, StatusMargin::Aman);
    assert_eq!(d.status_baru, StatusMargin::Tipis);

    // Simulasi tidak mengubah data asli
    assert_eq!(k.bahan(MENTEGA).unwrap().harga_beli, dec!(80000));
    assert_eq!(
        ke_rupiah(k.hitung_hpp(NASTAR).unwrap().hpp_per_porsi).unwrap(),
        18_200
    );
}
