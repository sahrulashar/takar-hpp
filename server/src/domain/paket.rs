//! Paket gratis vs Pro. Satu-satunya tempat angka batas paket gratis.
//!
//! Gratis: maksimal 5 resep, riwayat harga 30 hari terakhir.
//! Pro: resep tanpa batas, riwayat harga lengkap, ekspor PDF.
//! Batas ini diperiksa di SERVER, bukan hanya di aplikasi, supaya tidak bisa diakali.

use crate::error::{Hasil, TakarError};

pub const BATAS_RESEP_GRATIS: i64 = 5;
pub const HARI_RIWAYAT_GRATIS: i64 = 30;

/// Boleh menambah satu resep lagi?
pub fn cek_tambah_resep(pro: bool, jumlah_sekarang: i64) -> Hasil<()> {
    if pro || jumlah_sekarang < BATAS_RESEP_GRATIS {
        return Ok(());
    }
    Err(TakarError::khusus_pro(format!(
        "Paket gratis maksimal {BATAS_RESEP_GRATIS} resep. Upgrade ke Pro untuk resep tanpa batas."
    )))
}

/// Boleh memulihkan cadangan berisi `jumlah` resep?
pub fn cek_pulihkan(pro: bool, jumlah: usize) -> Hasil<()> {
    if pro || jumlah as i64 <= BATAS_RESEP_GRATIS {
        return Ok(());
    }
    Err(TakarError::khusus_pro(format!(
        "Cadangan ini berisi {jumlah} resep, sedangkan paket gratis maksimal \
         {BATAS_RESEP_GRATIS}. Upgrade ke Pro untuk memulihkannya."
    )))
}

/// Ekspor PDF khusus Pro.
pub fn cek_ekspor_pdf(pro: bool) -> Hasil<()> {
    if pro {
        Ok(())
    } else {
        Err(TakarError::khusus_pro(
            "Ekspor PDF khusus Pro. Upgrade untuk membagikan kartu resep sebagai PDF.",
        ))
    }
}

/// Batas umur riwayat harga yang ditampilkan (`None` = semua).
pub fn hari_riwayat(pro: bool) -> Option<i64> {
    (!pro).then_some(HARI_RIWAYAT_GRATIS)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::error::KodeError;

    #[test]
    fn gratis_maksimal_lima_resep() {
        for n in 0..5 {
            assert!(cek_tambah_resep(false, n).is_ok());
        }
        let e = cek_tambah_resep(false, 5).unwrap_err();
        assert_eq!(e.kode, KodeError::KhususPro);
        assert!(cek_tambah_resep(true, 500).is_ok());
    }

    #[test]
    fn pulihkan_mengikuti_batas() {
        assert!(cek_pulihkan(false, 5).is_ok());
        assert!(cek_pulihkan(false, 6).is_err());
        assert!(cek_pulihkan(true, 60).is_ok());
    }

    #[test]
    fn pdf_dan_riwayat() {
        assert!(cek_ekspor_pdf(false).is_err());
        assert!(cek_ekspor_pdf(true).is_ok());
        assert_eq!(hari_riwayat(false), Some(30));
        assert_eq!(hari_riwayat(true), None);
    }
}
