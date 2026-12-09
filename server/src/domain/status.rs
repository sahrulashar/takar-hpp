//! Status margin sebuah resep (bagian 7.5 prompt).

use rust_decimal::Decimal;

use crate::domain::harga::{analisis_harga, validasi_margin};
use crate::error::Hasil;

#[derive(Debug, Clone, Copy, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum StatusMargin {
    /// margin_aktual ≥ target_margin
    Aman,
    /// 0 ≤ margin_aktual < target_margin
    Tipis,
    /// margin_aktual < 0
    Rugi,
    /// harga jual belum diisi
    BelumAdaHarga,
}

impl StatusMargin {
    /// Label untuk UI dan teks bagikan.
    pub fn label(self) -> &'static str {
        match self {
            StatusMargin::Aman => "Aman",
            StatusMargin::Tipis => "Tipis",
            StatusMargin::Rugi => "Rugi",
            StatusMargin::BelumAdaHarga => "Belum ada harga",
        }
    }
}

/// Status dari margin aktual (`None` = harga jual belum diisi).
pub fn status_dari_margin(
    margin_aktual_persen: Option<Decimal>,
    target_margin_persen: Decimal,
) -> StatusMargin {
    match margin_aktual_persen {
        None => StatusMargin::BelumAdaHarga,
        Some(m) if m < Decimal::ZERO => StatusMargin::Rugi,
        Some(m) if m < target_margin_persen => StatusMargin::Tipis,
        Some(_) => StatusMargin::Aman,
    }
}

/// Status sebuah resep langsung dari harga jual, HPP, dan komisi channel.
pub fn status_resep(
    harga_jual: Option<Decimal>,
    hpp_per_porsi: Decimal,
    komisi_persen: Decimal,
    target_margin_persen: Decimal,
) -> Hasil<StatusMargin> {
    validasi_margin(target_margin_persen)?;
    let margin = match harga_jual {
        None => None,
        Some(harga) => {
            Some(analisis_harga(harga, hpp_per_porsi, komisi_persen)?.margin_aktual_persen)
        }
    };
    Ok(status_dari_margin(margin, target_margin_persen))
}

#[cfg(test)]
mod tests {
    use super::*;
    use rust_decimal_macros::dec;

    #[test]
    fn batas_status() {
        let target = dec!(40);
        assert_eq!(
            status_dari_margin(None, target),
            StatusMargin::BelumAdaHarga
        );
        assert_eq!(
            status_dari_margin(Some(dec!(40)), target),
            StatusMargin::Aman
        );
        assert_eq!(
            status_dari_margin(Some(dec!(55)), target),
            StatusMargin::Aman
        );
        assert_eq!(
            status_dari_margin(Some(dec!(39.99)), target),
            StatusMargin::Tipis
        );
        assert_eq!(
            status_dari_margin(Some(dec!(0)), target),
            StatusMargin::Tipis
        );
        assert_eq!(
            status_dari_margin(Some(dec!(-0.01)), target),
            StatusMargin::Rugi
        );
    }

    #[test]
    fn status_resep_nastar() {
        let target = dec!(40);
        // 30.500 vs HPP 18.200 → margin 40,33% → Aman
        assert_eq!(
            status_resep(Some(dec!(30500)), dec!(18200), dec!(0), target).unwrap(),
            StatusMargin::Aman
        );
        // Dijual 30.500 lewat ojol komisi 20% → margin 20,33% → Tipis
        assert_eq!(
            status_resep(Some(dec!(30500)), dec!(18200), dec!(20), target).unwrap(),
            StatusMargin::Tipis
        );
        assert_eq!(
            status_resep(Some(dec!(18000)), dec!(18200), dec!(0), target).unwrap(),
            StatusMargin::Rugi
        );
        assert_eq!(
            status_resep(None, dec!(18200), dec!(0), target).unwrap(),
            StatusMargin::BelumAdaHarga
        );
    }

    #[test]
    fn label_status() {
        assert_eq!(StatusMargin::BelumAdaHarga.label(), "Belum ada harga");
        assert_eq!(StatusMargin::Rugi.label(), "Rugi");
    }
}
