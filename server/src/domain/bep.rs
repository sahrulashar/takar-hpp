//! Titik impas / BEP (bagian 7.6 prompt).

use rust_decimal::prelude::ToPrimitive;
use rust_decimal::Decimal;

use crate::error::{Hasil, TakarError};

pub const HARI_BUKA_DEFAULT: u32 = 26;

#[derive(Debug, Clone, PartialEq)]
pub enum HasilBep {
    /// Kontribusi per porsi ≤ 0: "Tidak akan balik modal di harga ini".
    TidakBalikModal { kontribusi_per_porsi: Decimal },
    BalikModal {
        /// `harga_jual − hpp_per_porsi`
        kontribusi_per_porsi: Decimal,
        porsi_per_bulan: i64,
        rupiah_per_bulan: Decimal,
        porsi_per_hari: i64,
    },
}

/// ```text
/// kontribusi_per_porsi = harga_jual − hpp_per_porsi
/// bep_porsi_per_bulan  = ceil(biaya_tetap_bulanan / kontribusi_per_porsi)
/// bep_rupiah           = bep_porsi_per_bulan × harga_jual
/// bep_porsi_per_hari   = ceil(bep_porsi_per_bulan / hari_buka_per_bulan)
/// ```
pub fn hitung_bep(
    biaya_tetap_bulanan: Decimal,
    harga_jual: Decimal,
    hpp_per_porsi: Decimal,
    hari_buka_per_bulan: u32,
) -> Hasil<HasilBep> {
    if biaya_tetap_bulanan < Decimal::ZERO {
        return Err(TakarError::validasi(
            "Biaya tetap bulanan tidak boleh minus",
        ));
    }
    if harga_jual <= Decimal::ZERO {
        return Err(TakarError::validasi("Harga jual harus lebih dari 0"));
    }
    if hpp_per_porsi < Decimal::ZERO {
        return Err(TakarError::validasi("HPP tidak boleh minus"));
    }
    if !(1..=31).contains(&hari_buka_per_bulan) {
        return Err(TakarError::validasi(
            "Hari buka per bulan harus antara 1 dan 31",
        ));
    }

    let kontribusi_per_porsi = harga_jual - hpp_per_porsi;
    if kontribusi_per_porsi <= Decimal::ZERO {
        return Ok(HasilBep::TidakBalikModal {
            kontribusi_per_porsi,
        });
    }

    let porsi = (biaya_tetap_bulanan / kontribusi_per_porsi).ceil();
    let porsi_per_bulan = porsi
        .to_i64()
        .ok_or_else(|| TakarError::validasi("Target penjualan terlalu besar untuk dihitung"))?;
    let porsi_per_hari = (porsi / Decimal::from(hari_buka_per_bulan))
        .ceil()
        .to_i64()
        .unwrap_or(i64::MAX);

    Ok(HasilBep::BalikModal {
        kontribusi_per_porsi,
        porsi_per_bulan,
        rupiah_per_bulan: porsi * harga_jual,
        porsi_per_hari,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use rust_decimal_macros::dec;

    #[test]
    fn bep_nastar() {
        // 1.500.000 / 12.300 = 121,95 → 122 toples; 122 × 30.500 = 3.721.000; 122/26 → 5/hari
        let h = hitung_bep(dec!(1500000), dec!(30500), dec!(18200), HARI_BUKA_DEFAULT).unwrap();
        assert_eq!(
            h,
            HasilBep::BalikModal {
                kontribusi_per_porsi: dec!(12300),
                porsi_per_bulan: 122,
                rupiah_per_bulan: dec!(3721000),
                porsi_per_hari: 5,
            }
        );
    }

    #[test]
    fn tidak_balik_modal() {
        let h = hitung_bep(dec!(1500000), dec!(18200), dec!(18200), 26).unwrap();
        assert_eq!(
            h,
            HasilBep::TidakBalikModal {
                kontribusi_per_porsi: dec!(0)
            }
        );
        let h = hitung_bep(dec!(1500000), dec!(15000), dec!(18200), 26).unwrap();
        assert!(matches!(h, HasilBep::TidakBalikModal { .. }));
    }

    #[test]
    fn tanpa_biaya_tetap() {
        let h = hitung_bep(dec!(0), dec!(30500), dec!(18200), 26).unwrap();
        assert!(matches!(
            h,
            HasilBep::BalikModal {
                porsi_per_bulan: 0,
                porsi_per_hari: 0,
                ..
            }
        ));
    }

    #[test]
    fn pas_habis_dibagi() {
        // 1.230.000 / 12.300 = 100 tepat → tidak dibulatkan naik
        let h = hitung_bep(dec!(1230000), dec!(30500), dec!(18200), 25).unwrap();
        assert!(matches!(
            h,
            HasilBep::BalikModal {
                porsi_per_bulan: 100,
                porsi_per_hari: 4,
                ..
            }
        ));
    }

    #[test]
    fn validasi_input() {
        assert!(hitung_bep(dec!(-1), dec!(30500), dec!(18200), 26).is_err());
        assert!(hitung_bep(dec!(1000), dec!(0), dec!(18200), 26).is_err());
        assert!(hitung_bep(dec!(1000), dec!(30500), dec!(18200), 0).is_err());
        assert!(hitung_bep(dec!(1000), dec!(30500), dec!(18200), 32).is_err());
    }
}
