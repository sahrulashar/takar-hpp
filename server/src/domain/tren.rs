//! Tren harga bahan: "Bahan yang harganya naik" di dashboard (bagian 8 prompt).
//!
//! Harga dibandingkan per satuan dasar (g / ml / pcs), jadi tetap benar walau ukuran
//! kemasan yang dibeli berubah (mis. dulu beli 1 kg, sekarang 500 g).

use rust_decimal::Decimal;

use crate::domain::satuan::Satuan;

/// Satu baris riwayat harga.
#[derive(Debug, Clone, PartialEq)]
pub struct TitikHarga {
    pub harga_beli: Decimal,
    pub jumlah_beli: Decimal,
    pub satuan_beli: Satuan,
    /// `true` jika dicatat di dalam jendela waktu yang dilihat (mis. 7 hari terakhir).
    pub dalam_jendela: bool,
}

impl TitikHarga {
    fn per_dasar(&self) -> Option<Decimal> {
        let isi = self.satuan_beli.ke_dasar(self.jumlah_beli);
        if isi <= Decimal::ZERO {
            return None;
        }
        Some(self.harga_beli / isi)
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct Kenaikan {
    /// Harga awal, disetarakan ke kemasan terbaru (mis. Rp80.000 untuk 1 kg).
    pub harga_lama: Decimal,
    /// Harga terbaru untuk kemasan terbaru.
    pub harga_baru: Decimal,
    pub jumlah_beli: Decimal,
    pub satuan_beli: Satuan,
    /// Persentase kenaikan per satuan dasar, selalu > 0.
    pub persen: Decimal,
}

/// Kenaikan harga sebuah bahan di dalam jendela waktu.
///
/// `riwayat` urut dari yang paling lama. Harga awal = catatan terakhir **sebelum** jendela;
/// jika bahan baru dibuat di dalam jendela, harga awal = catatan pertamanya.
/// Harga akhir = catatan terbaru. Mengembalikan `None` jika tidak ada perubahan di
/// dalam jendela atau harganya tidak naik.
pub fn kenaikan_harga(riwayat: &[TitikHarga]) -> Option<Kenaikan> {
    let akhir = riwayat.last()?;
    if !akhir.dalam_jendela {
        return None;
    }
    let awal = riwayat
        .iter()
        .rev()
        .find(|t| !t.dalam_jendela)
        .or_else(|| riwayat.first())?;
    if std::ptr::eq(awal, akhir) {
        return None;
    }
    let lama = awal.per_dasar()?;
    let baru = akhir.per_dasar()?;
    if lama <= Decimal::ZERO || baru <= lama {
        return None;
    }
    Some(Kenaikan {
        harga_lama: lama * akhir.satuan_beli.ke_dasar(akhir.jumlah_beli),
        harga_baru: akhir.harga_beli,
        jumlah_beli: akhir.jumlah_beli,
        satuan_beli: akhir.satuan_beli,
        persen: (baru / lama - Decimal::ONE) * Decimal::ONE_HUNDRED,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::domain::angka::ke_persen;
    use rust_decimal_macros::dec;

    fn titik(harga: Decimal, jumlah: Decimal, satuan: Satuan, dalam_jendela: bool) -> TitikHarga {
        TitikHarga {
            harga_beli: harga,
            jumlah_beli: jumlah,
            satuan_beli: satuan,
            dalam_jendela,
        }
    }

    #[test]
    fn mentega_naik_25_persen() {
        let r = [
            titik(dec!(80000), dec!(1), Satuan::Kilogram, false),
            titik(dec!(100000), dec!(1), Satuan::Kilogram, true),
        ];
        let k = kenaikan_harga(&r).unwrap();
        assert_eq!(k.harga_lama, dec!(80000));
        assert_eq!(k.harga_baru, dec!(100000));
        assert_eq!(k.persen, dec!(25));
    }

    #[test]
    fn dibandingkan_dengan_harga_sebelum_jendela() {
        // Sebelum jendela 10.000, lalu dua kali berubah di dalam jendela.
        let r = [
            titik(dec!(9000), dec!(1), Satuan::Kilogram, false),
            titik(dec!(10000), dec!(1), Satuan::Kilogram, false),
            titik(dec!(11000), dec!(1), Satuan::Kilogram, true),
            titik(dec!(12000), dec!(1), Satuan::Kilogram, true),
        ];
        assert_eq!(kenaikan_harga(&r).unwrap().persen, dec!(20));
    }

    #[test]
    fn bahan_baru_di_dalam_jendela() {
        let r = [
            titik(dec!(10000), dec!(1), Satuan::Kilogram, true),
            titik(dec!(13000), dec!(1), Satuan::Kilogram, true),
        ];
        assert_eq!(kenaikan_harga(&r).unwrap().persen, dec!(30));
        // Hanya satu catatan: belum ada pembanding
        assert_eq!(kenaikan_harga(&r[..1]), None);
    }

    #[test]
    fn ganti_ukuran_kemasan() {
        // Dulu Rp14.000 / 1 kg, sekarang Rp8.000 / 500 g (= Rp16.000 / kg)
        let r = [
            titik(dec!(14000), dec!(1), Satuan::Kilogram, false),
            titik(dec!(8000), dec!(500), Satuan::Gram, true),
        ];
        let k = kenaikan_harga(&r).unwrap();
        assert_eq!(k.harga_lama, dec!(7000));
        assert_eq!(k.harga_baru, dec!(8000));
        assert_eq!(k.satuan_beli, Satuan::Gram);
        assert_eq!(ke_persen(k.persen), 14.29);
    }

    #[test]
    fn tidak_dihitung_jika_tidak_naik() {
        // Turun
        let r = [
            titik(dec!(10000), dec!(1), Satuan::Kilogram, false),
            titik(dec!(9000), dec!(1), Satuan::Kilogram, true),
        ];
        assert_eq!(kenaikan_harga(&r), None);
        // Sama per gram walau kemasan beda
        let r = [
            titik(dec!(10000), dec!(1), Satuan::Kilogram, false),
            titik(dec!(5000), dec!(500), Satuan::Gram, true),
        ];
        assert_eq!(kenaikan_harga(&r), None);
        // Naik, tapi sudah lebih dari 7 hari lalu
        let r = [
            titik(dec!(10000), dec!(1), Satuan::Kilogram, false),
            titik(dec!(15000), dec!(1), Satuan::Kilogram, false),
        ];
        assert_eq!(kenaikan_harga(&r), None);
        assert_eq!(kenaikan_harga(&[]), None);
    }
}
