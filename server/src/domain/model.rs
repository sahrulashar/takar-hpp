//! Model data domain (tanpa database). Lapisan `db/` nanti mengisi struct ini
//! dari SQLite, lalu `domain/` menghitung di atasnya.

use std::fmt;
use std::str::FromStr;

use rust_decimal::Decimal;

use crate::domain::satuan::Satuan;
use crate::error::{Hasil, TakarError};

/// Batas atas susut (bagian yang terbuang), dalam persen.
pub const SUSUT_MAKS_PERSEN: i64 = 90;

pub const KATEGORI_BAHAN: [&str; 8] = [
    "Bumbu",
    "Sayur",
    "Protein",
    "Tepung & Gula",
    "Minyak & Lemak",
    "Minuman",
    "Kemasan",
    "Lainnya",
];

pub const KATEGORI_RESEP: [&str; 4] = ["Makanan", "Minuman", "Kue", "Lainnya"];

/// Cocokkan kategori (tanpa membedakan huruf besar/kecil) dengan daftar resmi,
/// lalu kembalikan ejaan resminya.
pub fn kategori_resmi(kategori: &str, daftar: &[&str]) -> Hasil<String> {
    let teks = kategori.trim();
    daftar
        .iter()
        .find(|k| k.eq_ignore_ascii_case(teks))
        .map(|k| k.to_string())
        .ok_or_else(|| {
            TakarError::validasi(format!(
                "Kategori \"{teks}\" tidak dikenal. Pilih salah satu: {}",
                daftar.join(", ")
            ))
        })
}

#[derive(Debug, Clone, PartialEq)]
pub struct Bahan {
    pub id: i64,
    pub nama: String,
    /// Harga untuk `jumlah_beli` (rupiah).
    pub harga_beli: Decimal,
    pub jumlah_beli: Decimal,
    pub satuan_beli: Satuan,
    /// 0–90. Bagian yang dibuang, mis. kulit/batang cabai.
    pub susut_persen: Decimal,
}

impl Bahan {
    pub fn validasi(&self) -> Hasil<()> {
        let nama = self.nama.trim();
        if nama.is_empty() {
            return Err(TakarError::validasi("Nama bahan wajib diisi"));
        }
        if self.harga_beli <= Decimal::ZERO {
            return Err(TakarError::validasi(format!(
                "Harga beli {nama} harus lebih dari 0"
            )));
        }
        if self.jumlah_beli <= Decimal::ZERO {
            return Err(TakarError::validasi(format!(
                "Jumlah beli {nama} harus lebih dari 0"
            )));
        }
        if self.susut_persen < Decimal::ZERO || self.susut_persen > Decimal::from(SUSUT_MAKS_PERSEN)
        {
            return Err(TakarError::validasi(format!(
                "Susut {nama} harus antara 0 dan {SUSUT_MAKS_PERSEN}%"
            )));
        }
        Ok(())
    }
}

/// Isi sebuah item resep: bahan, atau resep lain (sub-resep).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Komponen {
    Bahan(i64),
    SubResep(i64),
}

#[derive(Debug, Clone, PartialEq)]
pub struct ItemResep {
    pub komponen: Komponen,
    pub jumlah: Decimal,
    pub satuan: Satuan,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum BasisBiaya {
    /// Dibagi rata ke semua porsi dalam satu batch (mis. gas).
    PerBatch,
    /// Ditambahkan ke setiap porsi (mis. toples + label).
    PerPorsi,
}

impl BasisBiaya {
    /// Teks yang disimpan di database.
    pub fn kode(self) -> &'static str {
        match self {
            BasisBiaya::PerBatch => "PER_BATCH",
            BasisBiaya::PerPorsi => "PER_PORSI",
        }
    }
}

impl fmt::Display for BasisBiaya {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.kode())
    }
}

impl FromStr for BasisBiaya {
    type Err = TakarError;

    fn from_str(s: &str) -> Result<Self, Self::Err> {
        match s.trim().to_ascii_uppercase().as_str() {
            "PER_BATCH" => Ok(BasisBiaya::PerBatch),
            "PER_PORSI" => Ok(BasisBiaya::PerPorsi),
            lain => Err(TakarError::validasi(format!(
                "Basis biaya \"{lain}\" tidak dikenal"
            ))),
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct BiayaLain {
    pub nama: String,
    pub nominal: Decimal,
    pub basis: BasisBiaya,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Resep {
    pub id: i64,
    pub nama: String,
    pub hasil_jumlah: Decimal,
    /// Bebas ("toples", "porsi", "cup") atau satuan terukur ("g", "ml", "pcs").
    /// Wajib terukur jika resep ini dipakai sebagai sub-resep.
    pub hasil_satuan: String,
    /// Harga jual yang sekarang dipakai pemilik, untuk 1 satuan hasil.
    pub harga_jual: Option<Decimal>,
    pub item: Vec<ItemResep>,
    pub biaya_lain: Vec<BiayaLain>,
}

impl Resep {
    pub fn validasi(&self) -> Hasil<()> {
        let nama = self.nama.trim();
        if nama.is_empty() {
            return Err(TakarError::validasi("Nama resep wajib diisi"));
        }
        if self.hasil_jumlah <= Decimal::ZERO {
            return Err(TakarError::validasi(format!(
                "Jumlah hasil resep {nama} harus lebih dari 0"
            )));
        }
        if self.hasil_satuan.trim().is_empty() {
            return Err(TakarError::validasi(format!(
                "Satuan hasil resep {nama} wajib diisi"
            )));
        }
        if let Some(harga) = self.harga_jual {
            if harga <= Decimal::ZERO {
                return Err(TakarError::validasi("Harga jual harus lebih dari 0"));
            }
        }
        if self.item.iter().any(|i| i.jumlah <= Decimal::ZERO) {
            return Err(TakarError::validasi(format!(
                "Jumlah setiap bahan di resep {nama} harus lebih dari 0"
            )));
        }
        for biaya in &self.biaya_lain {
            if biaya.nama.trim().is_empty() {
                return Err(TakarError::validasi("Nama biaya lain wajib diisi"));
            }
            if biaya.nominal < Decimal::ZERO {
                return Err(TakarError::validasi(format!(
                    "Biaya {} tidak boleh minus",
                    biaya.nama.trim()
                )));
            }
        }
        Ok(())
    }

    /// Satuan hasil jika terukur (g, ml, pcs, ...); `None` untuk "toples", "porsi", dst.
    pub fn satuan_hasil_terukur(&self) -> Option<Satuan> {
        self.hasil_satuan.parse().ok()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use rust_decimal_macros::dec;

    fn cabai() -> Bahan {
        Bahan {
            id: 1,
            nama: "Cabai".into(),
            harga_beli: dec!(40000),
            jumlah_beli: dec!(1),
            satuan_beli: Satuan::Kilogram,
            susut_persen: dec!(10),
        }
    }

    #[test]
    fn validasi_bahan() {
        assert!(cabai().validasi().is_ok());

        let mut b = cabai();
        b.harga_beli = dec!(0);
        assert_eq!(
            b.validasi().unwrap_err().pesan,
            "Harga beli Cabai harus lebih dari 0"
        );

        let mut b = cabai();
        b.jumlah_beli = dec!(-1);
        assert!(b.validasi().is_err());

        let mut b = cabai();
        b.susut_persen = dec!(90);
        assert!(b.validasi().is_ok());
        b.susut_persen = dec!(90.01);
        assert!(b.validasi().is_err());
        b.susut_persen = dec!(-1);
        assert!(b.validasi().is_err());

        let mut b = cabai();
        b.nama = "  ".into();
        assert!(b.validasi().is_err());
    }

    #[test]
    fn kategori_dicocokkan_ke_ejaan_resmi() {
        assert_eq!(
            kategori_resmi(" tepung & gula ", &KATEGORI_BAHAN).unwrap(),
            "Tepung & Gula"
        );
        assert_eq!(kategori_resmi("KUE", &KATEGORI_RESEP).unwrap(), "Kue");
        assert!(kategori_resmi("Elektronik", &KATEGORI_BAHAN).is_err());
    }

    #[test]
    fn basis_biaya_bolak_balik() {
        for b in [BasisBiaya::PerBatch, BasisBiaya::PerPorsi] {
            assert_eq!(b.kode().parse::<BasisBiaya>().unwrap(), b);
        }
        assert_eq!(
            "per_porsi".parse::<BasisBiaya>().unwrap(),
            BasisBiaya::PerPorsi
        );
        assert!("BULANAN".parse::<BasisBiaya>().is_err());
    }

    #[test]
    fn satuan_hasil_terukur() {
        let mut r = Resep {
            id: 1,
            nama: "Saus".into(),
            hasil_jumlah: dec!(1),
            hasil_satuan: "kg".into(),
            harga_jual: None,
            item: vec![],
            biaya_lain: vec![],
        };
        assert_eq!(r.satuan_hasil_terukur(), Some(Satuan::Kilogram));
        r.hasil_satuan = "toples".into();
        assert_eq!(r.satuan_hasil_terukur(), None);
    }

    #[test]
    fn validasi_resep() {
        let mut r = Resep {
            id: 1,
            nama: "Nastar".into(),
            hasil_jumlah: dec!(4),
            hasil_satuan: "toples".into(),
            harga_jual: Some(dec!(30500)),
            item: vec![ItemResep {
                komponen: Komponen::Bahan(1),
                jumlah: dec!(500),
                satuan: Satuan::Gram,
            }],
            biaya_lain: vec![BiayaLain {
                nama: "Gas".into(),
                nominal: dec!(5000),
                basis: BasisBiaya::PerBatch,
            }],
        };
        assert!(r.validasi().is_ok());

        r.hasil_jumlah = dec!(0);
        assert!(r.validasi().is_err());
        r.hasil_jumlah = dec!(4);

        r.harga_jual = Some(dec!(0));
        assert!(r.validasi().is_err());
        r.harga_jual = None;
        assert!(r.validasi().is_ok());

        r.item[0].jumlah = dec!(0);
        assert!(r.validasi().is_err());
        r.item[0].jumlah = dec!(500);

        r.biaya_lain[0].nominal = dec!(-1);
        assert!(r.validasi().is_err());
    }
}
