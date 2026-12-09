//! Simulasi kenaikan/penurunan harga bahan (bagian 7.7 prompt).
//!
//! Bekerja di salinan `Katalog`, jadi tidak pernah mengubah data asli.

use rust_decimal::Decimal;

use crate::domain::harga::{analisis_harga, validasi_margin};
use crate::domain::hpp::Katalog;
use crate::domain::status::{status_dari_margin, StatusMargin};
use crate::error::{Hasil, TakarError};

#[derive(Debug, Clone, PartialEq)]
pub struct DampakResep {
    pub resep_id: i64,
    pub nama: String,
    pub hpp_lama: Decimal,
    pub hpp_baru: Decimal,
    /// `None` jika resep belum punya harga jual.
    pub margin_lama: Option<Decimal>,
    pub margin_baru: Option<Decimal>,
    pub status_lama: StatusMargin,
    pub status_baru: StatusMargin,
}

/// Hitung dampak perubahan harga satu bahan sebesar `persen_perubahan`
/// (mis. 25 = naik 25%, -10 = turun 10%) ke semua resep yang memakainya,
/// langsung maupun lewat sub-resep. Margin dihitung untuk jual langsung (komisi 0%).
/// Hasil diurutkan menurut nama resep.
pub fn simulasi_perubahan_harga(
    katalog: &Katalog,
    bahan_id: i64,
    persen_perubahan: Decimal,
    target_margin_persen: Decimal,
) -> Hasil<Vec<DampakResep>> {
    if persen_perubahan <= -Decimal::ONE_HUNDRED {
        return Err(TakarError::validasi(
            "Perubahan harga harus lebih dari -100%",
        ));
    }
    validasi_margin(target_margin_persen)?;

    let mut katalog_baru = katalog.clone();
    {
        let bahan = katalog_baru.bahan_mut(bahan_id)?;
        bahan.harga_beli *= Decimal::ONE + persen_perubahan / Decimal::ONE_HUNDRED;
    }

    let mut hasil = katalog
        .resep_memakai_bahan(bahan_id)
        .into_iter()
        .map(|resep_id| dampak(katalog, &katalog_baru, resep_id, target_margin_persen))
        .collect::<Hasil<Vec<_>>>()?;
    hasil.sort_by_key(|d| d.nama.to_lowercase());
    Ok(hasil)
}

/// Bandingkan dua keadaan katalog (sebelum & sesudah update harga massal).
/// Mengembalikan resep yang HPP per porsinya berubah, urut nama. Resep yang gagal
/// dihitung di salah satu keadaan dilewati.
pub fn bandingkan_katalog(
    lama: &Katalog,
    baru: &Katalog,
    target_margin_persen: Decimal,
) -> Hasil<Vec<DampakResep>> {
    validasi_margin(target_margin_persen)?;
    let mut hasil: Vec<DampakResep> = lama
        .semua_resep()
        .filter_map(|r| dampak(lama, baru, r.id, target_margin_persen).ok())
        .filter(|d| d.hpp_lama != d.hpp_baru)
        .collect();
    hasil.sort_by(|a, b| {
        a.nama
            .to_lowercase()
            .cmp(&b.nama.to_lowercase())
            .then(a.resep_id.cmp(&b.resep_id))
    });
    Ok(hasil)
}

/// HPP, margin (jual langsung, komisi 0%), dan status satu resep di dua keadaan katalog.
fn dampak(
    lama: &Katalog,
    baru: &Katalog,
    resep_id: i64,
    target_margin_persen: Decimal,
) -> Hasil<DampakResep> {
    let resep = lama.resep(resep_id)?;
    let hpp_lama = lama.hitung_hpp(resep_id)?.hpp_per_porsi;
    let hpp_baru = baru.hitung_hpp(resep_id)?.hpp_per_porsi;
    let margin = |hpp: Decimal| -> Hasil<Option<Decimal>> {
        resep
            .harga_jual
            .map(|harga| analisis_harga(harga, hpp, Decimal::ZERO).map(|a| a.margin_aktual_persen))
            .transpose()
    };
    let margin_lama = margin(hpp_lama)?;
    let margin_baru = margin(hpp_baru)?;
    Ok(DampakResep {
        resep_id,
        nama: resep.nama.clone(),
        hpp_lama,
        hpp_baru,
        status_lama: status_dari_margin(margin_lama, target_margin_persen),
        status_baru: status_dari_margin(margin_baru, target_margin_persen),
        margin_lama,
        margin_baru,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::domain::model::{Bahan, ItemResep, Komponen, Resep};
    use crate::domain::satuan::Satuan;
    use rust_decimal_macros::dec;

    fn katalog() -> Katalog {
        let mut k = Katalog::new();
        for (id, nama, harga) in [(1, "Gula", dec!(15000)), (2, "Kopi", dec!(100000))] {
            k.tambah_bahan(Bahan {
                id,
                nama: nama.into(),
                harga_beli: harga,
                jumlah_beli: dec!(1),
                satuan_beli: Satuan::Kilogram,
                susut_persen: dec!(0),
            });
        }
        let item = |bahan, gram| ItemResep {
            komponen: Komponen::Bahan(bahan),
            jumlah: gram,
            satuan: Satuan::Gram,
        };
        // Teh manis: 100 g gula (1.500) / 1 porsi, dijual 3.000
        k.tambah_resep(Resep {
            id: 1,
            nama: "Teh manis".into(),
            hasil_jumlah: dec!(1),
            hasil_satuan: "gelas".into(),
            harga_jual: Some(dec!(3000)),
            item: vec![item(1, dec!(100))],
            biaya_lain: vec![],
        });
        // Kopi pahit: tidak memakai gula
        k.tambah_resep(Resep {
            id: 2,
            nama: "Kopi pahit".into(),
            hasil_jumlah: dec!(1),
            hasil_satuan: "gelas".into(),
            harga_jual: Some(dec!(5000)),
            item: vec![item(2, dec!(15))],
            biaya_lain: vec![],
        });
        // Kopi gula aren: memakai gula, belum ada harga jual
        k.tambah_resep(Resep {
            id: 3,
            nama: "Es kopi gula".into(),
            hasil_jumlah: dec!(1),
            hasil_satuan: "cup".into(),
            harga_jual: None,
            item: vec![item(2, dec!(15)), item(1, dec!(20))],
            biaya_lain: vec![],
        });
        k
    }

    #[test]
    fn hanya_resep_terdampak_dan_urut_nama() {
        let k = katalog();
        let d = simulasi_perubahan_harga(&k, 1, dec!(100), dec!(40)).unwrap();
        let nama: Vec<&str> = d.iter().map(|x| x.nama.as_str()).collect();
        assert_eq!(nama, vec!["Es kopi gula", "Teh manis"]);

        let teh = &d[1];
        assert_eq!(teh.hpp_lama, dec!(1500));
        assert_eq!(teh.hpp_baru, dec!(3000));
        assert_eq!(teh.margin_lama, Some(dec!(50)));
        assert_eq!(teh.margin_baru, Some(dec!(0)));
        assert_eq!(teh.status_lama, StatusMargin::Aman);
        assert_eq!(teh.status_baru, StatusMargin::Tipis);

        let es = &d[0];
        assert_eq!(es.hpp_lama, dec!(1800));
        assert_eq!(es.hpp_baru, dec!(2100));
        assert_eq!(es.status_baru, StatusMargin::BelumAdaHarga);
    }

    #[test]
    fn harga_turun() {
        let k = katalog();
        let d = simulasi_perubahan_harga(&k, 1, dec!(-50), dec!(40)).unwrap();
        assert_eq!(d[1].hpp_baru, dec!(750));
    }

    #[test]
    fn data_asli_tidak_berubah() {
        let k = katalog();
        simulasi_perubahan_harga(&k, 1, dec!(30), dec!(40)).unwrap();
        assert_eq!(k.bahan(1).unwrap().harga_beli, dec!(15000));
        assert_eq!(k.hitung_hpp(1).unwrap().hpp_per_porsi, dec!(1500));
    }

    #[test]
    fn validasi_input() {
        let k = katalog();
        assert!(simulasi_perubahan_harga(&k, 1, dec!(-100), dec!(40)).is_err());
        assert!(simulasi_perubahan_harga(&k, 1, dec!(10), dec!(96)).is_err());
        assert!(simulasi_perubahan_harga(&k, 99, dec!(10), dec!(40)).is_err());
    }

    #[test]
    fn bandingkan_dua_katalog() {
        let lama = katalog();
        let mut baru = lama.clone();
        // Gula naik 2x, kopi tetap
        baru.bahan_mut(1).unwrap().harga_beli = dec!(30000);
        let d = bandingkan_katalog(&lama, &baru, dec!(40)).unwrap();
        let nama: Vec<&str> = d.iter().map(|x| x.nama.as_str()).collect();
        assert_eq!(nama, vec!["Es kopi gula", "Teh manis"]);
        assert_eq!(d[1].status_lama, StatusMargin::Aman);
        assert_eq!(d[1].status_baru, StatusMargin::Tipis);

        // Tidak ada perubahan → kosong
        assert!(bandingkan_katalog(&lama, &lama, dec!(40))
            .unwrap()
            .is_empty());
        assert!(bandingkan_katalog(&lama, &baru, dec!(96)).is_err());
    }
}
