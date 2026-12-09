//! Harga jual, margin, pembulatan, dan komisi channel (bagian 7.4 prompt).

use rust_decimal::{Decimal, RoundingStrategy};

use crate::error::{Hasil, KodeError, TakarError};

/// Batas atas target margin, dalam persen.
pub const MARGIN_MAKS_PERSEN: i64 = 95;

/// Kelipatan pembulatan harga jual.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Pembulatan {
    Ratusan,
    #[default]
    LimaRatusan,
    Ribuan,
}

impl Pembulatan {
    pub fn angka(self) -> i64 {
        match self {
            Pembulatan::Ratusan => 100,
            Pembulatan::LimaRatusan => 500,
            Pembulatan::Ribuan => 1000,
        }
    }

    pub fn nilai(self) -> Decimal {
        Decimal::from(self.angka())
    }

    pub fn dari_angka(angka: i64) -> Hasil<Self> {
        match angka {
            100 => Ok(Pembulatan::Ratusan),
            500 => Ok(Pembulatan::LimaRatusan),
            1000 => Ok(Pembulatan::Ribuan),
            _ => Err(TakarError::validasi("Pembulatan harus 100, 500, atau 1000")),
        }
    }
}

pub fn validasi_margin(margin_persen: Decimal) -> Hasil<()> {
    if margin_persen < Decimal::ZERO || margin_persen > Decimal::from(MARGIN_MAKS_PERSEN) {
        return Err(TakarError::validasi(format!(
            "Target margin harus antara 0 dan {MARGIN_MAKS_PERSEN}%"
        )));
    }
    Ok(())
}

pub fn validasi_komisi(komisi_persen: Decimal) -> Hasil<()> {
    if komisi_persen < Decimal::ZERO || komisi_persen >= Decimal::ONE_HUNDRED {
        return Err(TakarError::validasi(
            "Komisi harus 0% atau lebih dan kurang dari 100%",
        ));
    }
    Ok(())
}

/// Bulatkan ke atas ke kelipatan terdekat (mis. 30.333 → 30.500 untuk kelipatan 500).
///
/// Nilai dibulatkan dulu ke 4 desimal, supaya sisa pembagian `Decimal` yang sangat
/// kecil (mis. 30000,0000000000000000001) tidak ikut menaikkan harga satu kelipatan.
pub fn bulatkan_ke_atas(nilai: Decimal, kelipatan: Decimal) -> Decimal {
    let rapi = nilai.round_dp_with_strategy(4, RoundingStrategy::MidpointAwayFromZero);
    (rapi / kelipatan).ceil() * kelipatan
}

/// Rumus 7.4 (metode margin):
/// `harga_saran = hpp_per_porsi / (1 − margin/100 − komisi/100)`, lalu dibulatkan ke atas.
pub fn harga_saran(
    hpp_per_porsi: Decimal,
    margin_persen: Decimal,
    komisi_persen: Decimal,
    pembulatan: Pembulatan,
) -> Hasil<Decimal> {
    if hpp_per_porsi < Decimal::ZERO {
        return Err(TakarError::validasi("HPP tidak boleh minus"));
    }
    validasi_margin(margin_persen)?;
    validasi_komisi(komisi_persen)?;
    if margin_persen + komisi_persen >= Decimal::ONE_HUNDRED {
        return Err(TakarError::new(
            KodeError::MarginKomisiTerlaluBesar,
            "Margin + komisi tidak boleh 100% atau lebih",
        ));
    }
    let pembagi = Decimal::ONE - (margin_persen + komisi_persen) / Decimal::ONE_HUNDRED;
    Ok(bulatkan_ke_atas(
        hpp_per_porsi / pembagi,
        pembulatan.nilai(),
    ))
}

/// Analisis sebuah harga jual (rumus 7.4 bagian "Tampilkan juga").
#[derive(Debug, Clone, PartialEq)]
pub struct AnalisisHarga {
    /// Potongan komisi per porsi dalam rupiah (`harga_jual × komisi/100`).
    pub potongan_komisi: Decimal,
    /// `harga_jual − hpp_per_porsi − potongan_komisi`
    pub untung_per_porsi: Decimal,
    /// `untung_per_porsi / harga_jual × 100`
    pub margin_aktual_persen: Decimal,
    /// `hpp_per_porsi / harga_jual × 100`
    pub food_cost_persen: Decimal,
}

pub fn analisis_harga(
    harga_jual: Decimal,
    hpp_per_porsi: Decimal,
    komisi_persen: Decimal,
) -> Hasil<AnalisisHarga> {
    if harga_jual <= Decimal::ZERO {
        return Err(TakarError::validasi("Harga jual harus lebih dari 0"));
    }
    if hpp_per_porsi < Decimal::ZERO {
        return Err(TakarError::validasi("HPP tidak boleh minus"));
    }
    validasi_komisi(komisi_persen)?;
    let potongan_komisi = harga_jual * komisi_persen / Decimal::ONE_HUNDRED;
    let untung_per_porsi = harga_jual - hpp_per_porsi - potongan_komisi;
    Ok(AnalisisHarga {
        potongan_komisi,
        untung_per_porsi,
        margin_aktual_persen: untung_per_porsi / harga_jual * Decimal::ONE_HUNDRED,
        food_cost_persen: hpp_per_porsi / harga_jual * Decimal::ONE_HUNDRED,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::domain::angka::ke_persen;
    use rust_decimal_macros::dec;

    #[test]
    fn harga_saran_nastar() {
        let p = Pembulatan::LimaRatusan;
        // 18.200 / 0,6 = 30.333,33 → 30.500
        assert_eq!(
            harga_saran(dec!(18200), dec!(40), dec!(0), p).unwrap(),
            dec!(30500)
        );
        // 18.200 / 0,4 = 45.500 (sudah kelipatan 500, tidak naik)
        assert_eq!(
            harga_saran(dec!(18200), dec!(40), dec!(20), p).unwrap(),
            dec!(45500)
        );
    }

    #[test]
    fn pembulatan_ke_atas() {
        assert_eq!(bulatkan_ke_atas(dec!(30333.33), dec!(100)), dec!(30400));
        assert_eq!(bulatkan_ke_atas(dec!(30333.33), dec!(500)), dec!(30500));
        assert_eq!(bulatkan_ke_atas(dec!(30333.33), dec!(1000)), dec!(31000));
        assert_eq!(bulatkan_ke_atas(dec!(30000), dec!(500)), dec!(30000));
        assert_eq!(bulatkan_ke_atas(dec!(30000.01), dec!(500)), dec!(30500));
        // sisa desimal yang sangat kecil diabaikan
        assert_eq!(
            bulatkan_ke_atas(dec!(30000.000000000000000001), dec!(500)),
            dec!(30000)
        );
        assert_eq!(bulatkan_ke_atas(dec!(0), dec!(500)), dec!(0));
    }

    #[test]
    fn pilihan_pembulatan() {
        assert_eq!(Pembulatan::dari_angka(100).unwrap(), Pembulatan::Ratusan);
        assert_eq!(Pembulatan::dari_angka(1000).unwrap(), Pembulatan::Ribuan);
        assert!(Pembulatan::dari_angka(250).is_err());
        assert_eq!(Pembulatan::default().angka(), 500);
    }

    #[test]
    fn margin_ditambah_komisi_100_ditolak() {
        let e = harga_saran(dec!(18200), dec!(60), dec!(40), Pembulatan::Ratusan).unwrap_err();
        assert_eq!(e.kode, KodeError::MarginKomisiTerlaluBesar);
        assert_eq!(e.pesan, "Margin + komisi tidak boleh 100% atau lebih");
        assert!(harga_saran(dec!(18200), dec!(80), dec!(30), Pembulatan::Ratusan).is_err());
    }

    #[test]
    fn validasi_input_harga_saran() {
        let p = Pembulatan::LimaRatusan;
        assert!(harga_saran(dec!(18200), dec!(96), dec!(0), p).is_err());
        assert!(harga_saran(dec!(18200), dec!(-1), dec!(0), p).is_err());
        assert!(harga_saran(dec!(18200), dec!(95), dec!(0), p).is_ok());
        assert!(harga_saran(dec!(18200), dec!(0), dec!(-5), p).is_err());
        assert!(harga_saran(dec!(-1), dec!(40), dec!(0), p).is_err());
    }

    #[test]
    fn analisis_harga_nastar() {
        // Harga jual 30.500, HPP 18.200, komisi 0
        let a = analisis_harga(dec!(30500), dec!(18200), dec!(0)).unwrap();
        assert_eq!(a.untung_per_porsi, dec!(12300));
        assert_eq!(a.potongan_komisi, dec!(0));
        assert_eq!(ke_persen(a.food_cost_persen), 59.67);
        assert_eq!(ke_persen(a.margin_aktual_persen), 40.33);
    }

    #[test]
    fn analisis_harga_dengan_komisi() {
        // Harga 45.500, komisi 20% → potongan 9.100, untung 18.200, margin 40%
        let a = analisis_harga(dec!(45500), dec!(18200), dec!(20)).unwrap();
        assert_eq!(a.potongan_komisi, dec!(9100));
        assert_eq!(a.untung_per_porsi, dec!(18200));
        assert_eq!(a.margin_aktual_persen, dec!(40));
    }

    #[test]
    fn analisis_harga_rugi_dan_validasi() {
        let a = analisis_harga(dec!(15000), dec!(18200), dec!(0)).unwrap();
        assert_eq!(a.untung_per_porsi, dec!(-3200));
        assert!(a.margin_aktual_persen < Decimal::ZERO);
        assert!(analisis_harga(dec!(0), dec!(18200), dec!(0)).is_err());
    }
}
