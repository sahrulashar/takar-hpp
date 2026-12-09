//! Satuan & konversi (bagian 6 prompt).
//!
//! Tiga dimensi dengan satuan dasar masing-masing: berat (g), volume (ml), jumlah (pcs).
//! Konversi hanya boleh dalam dimensi yang sama.

use std::fmt;
use std::str::FromStr;

use rust_decimal::Decimal;

use crate::error::{Hasil, KodeError, TakarError};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Dimensi {
    Berat,
    Volume,
    Jumlah,
}

impl Dimensi {
    pub fn satuan_dasar(self) -> Satuan {
        match self {
            Dimensi::Berat => Satuan::Gram,
            Dimensi::Volume => Satuan::Mililiter,
            Dimensi::Jumlah => Satuan::Pcs,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Satuan {
    // Berat
    Gram,
    Kilogram,
    Ons,
    Miligram,
    // Volume
    Mililiter,
    Liter,
    SendokMakan,
    SendokTeh,
    Gelas,
    // Jumlah
    Pcs,
    Butir,
    Buah,
    Lembar,
    Ikat,
    Bungkus,
    Sachet,
}

impl Satuan {
    pub const SEMUA: [Satuan; 16] = [
        Satuan::Gram,
        Satuan::Kilogram,
        Satuan::Ons,
        Satuan::Miligram,
        Satuan::Mililiter,
        Satuan::Liter,
        Satuan::SendokMakan,
        Satuan::SendokTeh,
        Satuan::Gelas,
        Satuan::Pcs,
        Satuan::Butir,
        Satuan::Buah,
        Satuan::Lembar,
        Satuan::Ikat,
        Satuan::Bungkus,
        Satuan::Sachet,
    ];

    /// Teks satuan, dipakai di UI dan disimpan di database.
    pub fn kode(self) -> &'static str {
        match self {
            Satuan::Gram => "g",
            Satuan::Kilogram => "kg",
            Satuan::Ons => "ons",
            Satuan::Miligram => "mg",
            Satuan::Mililiter => "ml",
            Satuan::Liter => "L",
            Satuan::SendokMakan => "sdm",
            Satuan::SendokTeh => "sdt",
            Satuan::Gelas => "gelas",
            Satuan::Pcs => "pcs",
            Satuan::Butir => "butir",
            Satuan::Buah => "buah",
            Satuan::Lembar => "lembar",
            Satuan::Ikat => "ikat",
            Satuan::Bungkus => "bungkus",
            Satuan::Sachet => "sachet",
        }
    }

    pub fn dimensi(self) -> Dimensi {
        match self {
            Satuan::Gram | Satuan::Kilogram | Satuan::Ons | Satuan::Miligram => Dimensi::Berat,
            Satuan::Mililiter
            | Satuan::Liter
            | Satuan::SendokMakan
            | Satuan::SendokTeh
            | Satuan::Gelas => Dimensi::Volume,
            Satuan::Pcs
            | Satuan::Butir
            | Satuan::Buah
            | Satuan::Lembar
            | Satuan::Ikat
            | Satuan::Bungkus
            | Satuan::Sachet => Dimensi::Jumlah,
        }
    }

    /// Berapa satuan dasar dalam 1 satuan ini (mis. kg → 1000 g).
    pub fn faktor(self) -> Decimal {
        match self {
            Satuan::Kilogram | Satuan::Liter => Decimal::ONE_THOUSAND,
            Satuan::Ons => Decimal::ONE_HUNDRED,
            Satuan::Miligram => Decimal::new(1, 3),
            Satuan::SendokMakan => Decimal::from(15),
            Satuan::SendokTeh => Decimal::from(5),
            Satuan::Gelas => Decimal::from(250),
            Satuan::Gram
            | Satuan::Mililiter
            | Satuan::Pcs
            | Satuan::Butir
            | Satuan::Buah
            | Satuan::Lembar
            | Satuan::Ikat
            | Satuan::Bungkus
            | Satuan::Sachet => Decimal::ONE,
        }
    }

    /// Satuan rumah tangga yang nilainya hanya perkiraan (ditandai "≈" di UI).
    pub fn perkiraan(self) -> bool {
        matches!(
            self,
            Satuan::SendokMakan | Satuan::SendokTeh | Satuan::Gelas
        )
    }

    /// Ubah `jumlah` dalam satuan ini ke satuan dasar dimensinya.
    pub fn ke_dasar(self, jumlah: Decimal) -> Decimal {
        jumlah * self.faktor()
    }

    /// Semua satuan dalam satu dimensi (untuk pilihan satuan di editor resep).
    pub fn sedimensi(dimensi: Dimensi) -> Vec<Satuan> {
        Satuan::SEMUA
            .iter()
            .copied()
            .filter(|s| s.dimensi() == dimensi)
            .collect()
    }
}

impl fmt::Display for Satuan {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.kode())
    }
}

impl FromStr for Satuan {
    type Err = TakarError;

    /// Case-insensitive, spasi di awal/akhir diabaikan.
    fn from_str(s: &str) -> Result<Self, Self::Err> {
        let teks = s.trim();
        Satuan::SEMUA
            .iter()
            .copied()
            .find(|x| x.kode().eq_ignore_ascii_case(teks))
            .ok_or_else(|| {
                TakarError::new(
                    KodeError::SatuanTidakDikenal,
                    format!("Satuan \"{teks}\" tidak dikenal"),
                )
            })
    }
}

/// Pastikan satuan pembelian bahan dan satuan pemakaian di resep satu dimensi.
pub fn pastikan_cocok(satuan_beli: Satuan, satuan_pakai: Satuan) -> Hasil<()> {
    if satuan_beli.dimensi() == satuan_pakai.dimensi() {
        Ok(())
    } else {
        Err(TakarError::new(
            KodeError::SatuanTidakCocok,
            format!(
                "Satuan tidak cocok: bahan dibeli dalam {satuan_beli} tapi resep memakai {satuan_pakai}"
            ),
        ))
    }
}

/// Konversi `jumlah` dari satu satuan ke satuan lain dalam dimensi yang sama.
pub fn konversi(jumlah: Decimal, dari: Satuan, ke: Satuan) -> Hasil<Decimal> {
    pastikan_cocok(dari, ke)?;
    Ok(dari.ke_dasar(jumlah) / ke.faktor())
}

#[cfg(test)]
mod tests {
    use super::*;
    use rust_decimal_macros::dec;

    #[test]
    fn konversi_berat() {
        assert_eq!(
            konversi(dec!(1), Satuan::Kilogram, Satuan::Gram).unwrap(),
            dec!(1000)
        );
        assert_eq!(
            konversi(dec!(2), Satuan::Ons, Satuan::Gram).unwrap(),
            dec!(200)
        );
        assert_eq!(
            konversi(dec!(500), Satuan::Miligram, Satuan::Gram).unwrap(),
            dec!(0.5)
        );
        assert_eq!(
            konversi(dec!(250), Satuan::Gram, Satuan::Kilogram).unwrap(),
            dec!(0.25)
        );
    }

    #[test]
    fn konversi_volume_dan_jumlah() {
        assert_eq!(
            konversi(dec!(1.5), Satuan::Liter, Satuan::Mililiter).unwrap(),
            dec!(1500)
        );
        assert_eq!(Satuan::SendokMakan.ke_dasar(dec!(2)), dec!(30));
        assert_eq!(Satuan::SendokTeh.ke_dasar(dec!(1)), dec!(5));
        assert_eq!(Satuan::Gelas.ke_dasar(dec!(1)), dec!(250));
        assert_eq!(
            konversi(dec!(3), Satuan::Butir, Satuan::Pcs).unwrap(),
            dec!(3)
        );
    }

    #[test]
    fn beda_dimensi_ditolak() {
        let e = konversi(dec!(1), Satuan::Kilogram, Satuan::Mililiter).unwrap_err();
        assert_eq!(e.kode, KodeError::SatuanTidakCocok);
        assert_eq!(
            e.pesan,
            "Satuan tidak cocok: bahan dibeli dalam kg tapi resep memakai ml"
        );
        assert!(pastikan_cocok(Satuan::Butir, Satuan::Gram).is_err());
    }

    #[test]
    fn parsing_case_insensitive() {
        assert_eq!("KG".parse::<Satuan>().unwrap(), Satuan::Kilogram);
        assert_eq!(" Ml ".parse::<Satuan>().unwrap(), Satuan::Mililiter);
        assert_eq!("l".parse::<Satuan>().unwrap(), Satuan::Liter);
        assert_eq!("Sachet".parse::<Satuan>().unwrap(), Satuan::Sachet);
        let e = "toples".parse::<Satuan>().unwrap_err();
        assert_eq!(e.kode, KodeError::SatuanTidakDikenal);
    }

    #[test]
    fn semua_satuan_bolak_balik() {
        for s in Satuan::SEMUA {
            assert_eq!(s.kode().parse::<Satuan>().unwrap(), s);
            assert_eq!(s.to_string(), s.kode());
        }
    }

    #[test]
    fn satuan_dasar_berfaktor_satu() {
        for d in [Dimensi::Berat, Dimensi::Volume, Dimensi::Jumlah] {
            assert_eq!(d.satuan_dasar().faktor(), Decimal::ONE);
            assert_eq!(d.satuan_dasar().dimensi(), d);
        }
    }

    #[test]
    fn penanda_perkiraan_dan_sedimensi() {
        assert!(Satuan::SendokMakan.perkiraan());
        assert!(Satuan::Gelas.perkiraan());
        assert!(!Satuan::Mililiter.perkiraan());
        assert_eq!(Satuan::sedimensi(Dimensi::Berat).len(), 4);
        assert_eq!(Satuan::sedimensi(Dimensi::Volume).len(), 5);
        assert_eq!(Satuan::sedimensi(Dimensi::Jumlah).len(), 7);
    }
}
