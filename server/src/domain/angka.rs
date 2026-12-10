//! Konversi angka di batas bridge (Flutter ↔ Rust).
//!
//! Aturan (bagian 4 prompt):
//! - uang masuk = `i64` rupiah bulat,
//! - jumlah/kuantitas & persen masuk = `f64` → `Decimal`, dibulatkan 4 desimal,
//! - uang keluar = `i64` rupiah (pembulatan half-up),
//! - persen keluar = `f64` dengan 2 desimal.
//!
//! Di luar modul ini semua perhitungan memakai `Decimal`.

use rust_decimal::prelude::{FromPrimitive, ToPrimitive};
use rust_decimal::{Decimal, RoundingStrategy};

use crate::error::{Hasil, TakarError};

/// Jumlah desimal untuk kuantitas & persen yang masuk dari Flutter.
pub const DESIMAL_INPUT: u32 = 4;

/// Rupiah bulat dari Flutter → `Decimal`.
pub fn rupiah(nominal: i64) -> Decimal {
    Decimal::from(nominal)
}

/// `f64` dari Flutter → `Decimal`, dibulatkan 4 desimal.
/// `nama_field` dipakai untuk pesan error, mis. "Jumlah".
pub fn dari_f64(nilai: f64, nama_field: &str) -> Hasil<Decimal> {
    if !nilai.is_finite() {
        return Err(TakarError::validasi(format!(
            "{nama_field} harus berupa angka"
        )));
    }
    let d = Decimal::from_f64(nilai)
        .ok_or_else(|| TakarError::validasi(format!("{nama_field} terlalu besar")))?;
    Ok(
        d.round_dp_with_strategy(DESIMAL_INPUT, RoundingStrategy::MidpointAwayFromZero)
            .normalize(),
    )
}

/// `Decimal` → rupiah bulat untuk Flutter (pembulatan half-up).
pub fn ke_rupiah(nilai: Decimal) -> Hasil<i64> {
    nilai
        .round_dp_with_strategy(0, RoundingStrategy::MidpointAwayFromZero)
        .to_i64()
        .ok_or_else(|| TakarError::validasi("Nominal terlalu besar"))
}

/// `Decimal` persen → `f64` 2 desimal untuk Flutter (mis. 59.67).
/// Dibulatkan 2 desimal untuk tampilan (mis. biaya per gram Rp44,44).
pub fn ke_desimal2(nilai: Decimal) -> f64 {
    ke_persen(nilai)
}

pub fn ke_persen(nilai: Decimal) -> f64 {
    nilai
        .round_dp_with_strategy(2, RoundingStrategy::MidpointAwayFromZero)
        .to_f64()
        .unwrap_or(0.0)
}

#[cfg(test)]
mod tests {
    use super::*;
    use rust_decimal_macros::dec;

    #[test]
    fn f64_dibulatkan_4_desimal() {
        assert_eq!(dari_f64(0.1, "Jumlah").unwrap(), dec!(0.1));
        assert_eq!(dari_f64(2.5, "Jumlah").unwrap(), dec!(2.5));
        assert_eq!(dari_f64(1.23456, "Jumlah").unwrap(), dec!(1.2346));
        assert_eq!(dari_f64(500.0, "Jumlah").unwrap(), dec!(500));
    }

    #[test]
    fn f64_tidak_valid_ditolak() {
        let e = dari_f64(f64::NAN, "Jumlah").unwrap_err();
        assert_eq!(e.pesan, "Jumlah harus berupa angka");
        assert!(dari_f64(f64::INFINITY, "Jumlah").is_err());
        assert!(dari_f64(1e40, "Jumlah").is_err());
    }

    #[test]
    fn rupiah_dibulatkan_half_up() {
        assert_eq!(ke_rupiah(dec!(30333.33)).unwrap(), 30333);
        assert_eq!(ke_rupiah(dec!(12300.5)).unwrap(), 12301);
        assert_eq!(ke_rupiah(dec!(12300.49)).unwrap(), 12300);
        assert_eq!(rupiah(14_000), dec!(14000));
    }

    #[test]
    fn persen_2_desimal() {
        assert_eq!(ke_persen(dec!(59.672131)), 59.67);
        assert_eq!(ke_persen(dec!(36.229508)), 36.23);
        assert_eq!(ke_persen(dec!(40.005)), 40.01);
    }
}
