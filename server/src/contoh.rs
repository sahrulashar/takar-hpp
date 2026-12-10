//! Data contoh untuk mencoba aplikasi (perintah `contoh <email>`).
//!
//! Semua data ditulis lewat fungsi `db::` biasa, jadi lolos validasi yang sama dengan API.
//! Bahan/resep yang namanya sudah ada dilewati, sehingga aman dijalankan ulang.

use std::collections::HashMap;

use rust_decimal::Decimal;
use sqlx::MySqlPool;

use crate::db::bahan::{self, InputBahan};
use crate::db::resep::{self, InputBiaya, InputItem, InputResep};
use crate::db::usaha;
use crate::domain::model::{BasisBiaya, Komponen};
use crate::domain::satuan::Satuan;
use crate::error::{Hasil, TakarError};

/// Biaya tetap contoh, dipasang hanya jika yang tersimpan masih di bawah Rp100.000.
const BIAYA_TETAP_CONTOH: i64 = 1_500_000;

/// (nama, kategori, harga beli, jumlah beli, satuan, harga lama & berapa hari lalu)
type ContohBahan = (
    &'static str,
    &'static str,
    i64,
    &'static str,
    &'static str,
    Option<(i64, i64)>,
);

const BAHAN: [ContohBahan; 16] = [
    (
        "Cabai merah keriting",
        "Sayur",
        85_000,
        "1",
        "kg",
        Some((60_000, 20)),
    ),
    (
        "Bawang merah",
        "Bumbu",
        48_000,
        "1",
        "kg",
        Some((40_000, 14)),
    ),
    ("Bawang putih", "Bumbu", 35_000, "1", "kg", None),
    ("Beras", "Tepung & Gula", 70_000, "5", "kg", None),
    (
        "Ayam fillet",
        "Protein",
        58_000,
        "1",
        "kg",
        Some((55_000, 25)),
    ),
    (
        "Minyak goreng",
        "Minyak & Lemak",
        40_000,
        "2",
        "L",
        Some((36_000, 18)),
    ),
    ("Kecap manis", "Bumbu", 23_000, "520", "ml", None),
    ("Susu UHT full cream", "Minuman", 19_000, "1", "L", None),
    (
        "Kopi bubuk robusta",
        "Minuman",
        95_000,
        "1",
        "kg",
        Some((85_000, 30)),
    ),
    ("Gula aren cair", "Tepung & Gula", 30_000, "500", "ml", None),
    ("Es batu", "Lainnya", 10_000, "5", "kg", None),
    ("Cup plastik 16oz", "Kemasan", 45_000, "50", "pcs", None),
    ("Kotak nasi", "Kemasan", 35_000, "50", "pcs", None),
    ("Cokelat batang", "Tepung & Gula", 32_000, "250", "g", None),
    ("Keju cheddar", "Protein", 25_000, "170", "g", None),
    ("Daun jeruk", "Bumbu", 5_000, "1", "ikat", None),
];

/// Isi resep: (nama bahan atau resep, jumlah, satuan). Nama resep diawali "@".
type Isi = &'static [(&'static str, &'static str, &'static str)];

struct ContohResep {
    nama: &'static str,
    kategori: &'static str,
    hasil: (&'static str, &'static str),
    harga_jual: Option<i64>,
    isi: Isi,
    biaya: &'static [(&'static str, i64, BasisBiaya)],
}

/// Urutan penting: sub-resep dibuat lebih dulu.
const RESEP: [ContohResep; 5] = [
    ContohResep {
        nama: "Sambal bawang",
        kategori: "Lainnya",
        hasil: ("250", "g"),
        harga_jual: None,
        isi: &[
            ("Cabai merah keriting", "150", "g"),
            ("Bawang merah", "50", "g"),
            ("Bawang putih", "20", "g"),
            ("Minyak goreng", "60", "ml"),
            ("Daun jeruk", "1", "ikat"),
        ],
        biaya: &[],
    },
    ContohResep {
        nama: "Nasi ayam geprek",
        kategori: "Makanan",
        hasil: ("10", "porsi"),
        harga_jual: Some(18_000),
        isi: &[
            ("Beras", "1", "kg"),
            ("Ayam fillet", "1", "kg"),
            ("Tepung terigu", "300", "g"),
            ("Telur", "2", "butir"),
            ("Minyak goreng", "500", "ml"),
            ("@Sambal bawang", "250", "g"),
            ("Kotak nasi", "10", "pcs"),
        ],
        biaya: &[("Gas", 6_000, BasisBiaya::PerBatch)],
    },
    ContohResep {
        nama: "Es kopi susu gula aren",
        kategori: "Minuman",
        hasil: ("10", "gelas"),
        harga_jual: Some(15_000),
        isi: &[
            ("Kopi bubuk robusta", "150", "g"),
            ("Susu UHT full cream", "1500", "ml"),
            ("Gula aren cair", "300", "ml"),
            ("Es batu", "1.5", "kg"),
            ("Cup plastik 16oz", "10", "pcs"),
        ],
        biaya: &[],
    },
    ContohResep {
        nama: "Kastengel",
        kategori: "Kue",
        hasil: ("5", "toples"),
        harga_jual: Some(45_000),
        isi: &[
            ("Tepung terigu", "500", "g"),
            ("Mentega", "400", "g"),
            ("Keju cheddar", "340", "g"),
            ("Telur", "3", "butir"),
        ],
        biaya: &[
            ("Gas dan listrik", 5_000, BasisBiaya::PerBatch),
            ("Toples dan label", 4_500, BasisBiaya::PerPorsi),
        ],
    },
    ContohResep {
        nama: "Brownies cokelat",
        kategori: "Kue",
        hasil: ("16", "potong"),
        harga_jual: Some(3_500),
        isi: &[
            ("Tepung terigu", "150", "g"),
            ("Cokelat batang", "250", "g"),
            ("Mentega", "150", "g"),
            ("Gula halus", "200", "g"),
            ("Telur", "4", "butir"),
        ],
        biaya: &[("Gas dan listrik", 4_000, BasisBiaya::PerBatch)],
    },
];

/// Jumlah data yang benar-benar ditambahkan.
#[derive(Debug, Default, PartialEq, Eq)]
pub struct Ringkasan {
    pub bahan: usize,
    pub resep: usize,
    pub biaya_tetap_diisi: bool,
}

fn angka(s: &str) -> Hasil<Decimal> {
    s.parse()
        .map_err(|_| TakarError::validasi(format!("Angka contoh tidak valid: {s}")))
}

/// Isi usaha dengan data contoh. Yang sudah ada (berdasarkan nama) tidak diubah.
pub async fn isi(pool: &MySqlPool, usaha_id: i64) -> Hasil<Ringkasan> {
    let mut hasil = Ringkasan::default();

    let mut id_bahan: HashMap<String, i64> = bahan::daftar(pool, usaha_id)
        .await?
        .into_iter()
        .map(|b| (b.nama.to_lowercase(), b.id))
        .collect();
    for (nama, kategori, harga, jumlah, satuan, lama) in BAHAN {
        if id_bahan.contains_key(&nama.to_lowercase()) {
            continue;
        }
        let mut input = InputBahan {
            nama: nama.into(),
            kategori: kategori.into(),
            harga_beli: lama.map_or(harga, |(h, _)| h),
            jumlah_beli: angka(jumlah)?,
            satuan_beli: satuan.parse::<Satuan>()?,
            nama_kemasan: None,
            susut_persen: Decimal::ZERO,
        };
        let baru = bahan::tambah(pool, usaha_id, &input).await?;
        if let Some((_, hari)) = lama {
            // Harga lama dicatat beberapa hari lalu, lalu harga sekarang dicatat hari ini,
            // supaya grafik/peringatan "harga bahan naik" punya cerita.
            sqlx::query(
                "UPDATE riwayat_harga SET tanggal = DATE_SUB(UTC_TIMESTAMP(), INTERVAL ? DAY) \
                 WHERE bahan_id = ?",
            )
            .bind(hari)
            .bind(baru.id)
            .execute(pool)
            .await?;
            input.harga_beli = harga;
            bahan::ubah(pool, usaha_id, baru.id, &input).await?;
        }
        id_bahan.insert(nama.to_lowercase(), baru.id);
        hasil.bahan += 1;
    }

    let mut id_resep: HashMap<String, i64> = resep::daftar(pool, usaha_id)
        .await?
        .into_iter()
        .map(|r| (r.nama.to_lowercase(), r.id))
        .collect();
    for r in &RESEP {
        if id_resep.contains_key(&r.nama.to_lowercase()) {
            continue;
        }
        let mut item = Vec::new();
        for (nama, jumlah, satuan) in r.isi {
            let komponen = match nama.strip_prefix('@') {
                Some(sub) => id_resep
                    .get(&sub.to_lowercase())
                    .copied()
                    .map(Komponen::SubResep),
                None => id_bahan
                    .get(&nama.to_lowercase())
                    .copied()
                    .map(Komponen::Bahan),
            }
            .ok_or_else(|| TakarError::validasi(format!("Bahan contoh {nama} tidak ditemukan")))?;
            item.push(InputItem {
                komponen,
                jumlah: angka(jumlah)?,
                satuan: satuan.parse::<Satuan>()?,
            });
        }
        let input = InputResep {
            nama: r.nama.into(),
            kategori: r.kategori.into(),
            hasil_jumlah: angka(r.hasil.0)?,
            hasil_satuan: r.hasil.1.into(),
            harga_jual: r.harga_jual,
            catatan: Some("Data contoh".into()),
            item,
            biaya_lain: r
                .biaya
                .iter()
                .map(|(nama, nominal, basis)| InputBiaya {
                    nama: (*nama).into(),
                    nominal: *nominal,
                    basis: *basis,
                })
                .collect(),
        };
        let id = resep::simpan(pool, usaha_id, None, &input).await?;
        id_resep.insert(r.nama.to_lowercase(), id);
        hasil.resep += 1;
    }

    let mut pengaturan = usaha::ambil_pengaturan(pool, usaha_id).await?;
    if pengaturan.biaya_tetap_bulanan < 100_000 {
        pengaturan.biaya_tetap_bulanan = BIAYA_TETAP_CONTOH;
        usaha::simpan_pengaturan(pool, usaha_id, &pengaturan).await?;
        hasil.biaya_tetap_diisi = true;
    }
    Ok(hasil)
}
