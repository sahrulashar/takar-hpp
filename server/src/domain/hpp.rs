//! Perhitungan HPP (bagian 7.1–7.3 prompt), termasuk sub-resep & deteksi siklus.

use std::collections::HashMap;

use rust_decimal::Decimal;

use crate::domain::model::{Bahan, BasisBiaya, Komponen, Resep};
use crate::domain::satuan::{self, Satuan};
use crate::error::{Hasil, KodeError, TakarError};

/// Rumus 7.1: biaya per satuan dasar (g / ml / pcs) yang benar-benar terpakai.
///
/// ```text
/// isi_dasar       = jumlah_beli × faktor(satuan_beli)
/// isi_terpakai    = isi_dasar × (1 − susut_persen/100)
/// biaya_per_dasar = harga_beli / isi_terpakai
/// ```
pub fn biaya_per_dasar(bahan: &Bahan) -> Hasil<Decimal> {
    bahan.validasi()?;
    let isi_dasar = bahan.satuan_beli.ke_dasar(bahan.jumlah_beli);
    let isi_terpakai = isi_dasar * (Decimal::ONE - bahan.susut_persen / Decimal::ONE_HUNDRED);
    Ok(bahan.harga_beli / isi_terpakai)
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum JenisKomponen {
    Bahan,
    SubResep,
    BiayaPerBatch,
    BiayaPerPorsi,
}

/// Satu baris rincian biaya (untuk tabel & pie chart).
#[derive(Debug, Clone, PartialEq)]
pub struct KomponenBiaya {
    pub nama: String,
    pub jenis: JenisKomponen,
    /// Biaya sesuai basisnya: per batch untuk bahan/sub-resep/PER_BATCH, per porsi untuk PER_PORSI.
    pub biaya: Decimal,
    /// Bagian komponen ini di HPP per porsi.
    pub per_porsi: Decimal,
    /// Persen dari HPP per porsi.
    pub persen_hpp: Decimal,
}

/// Hasil rumus 7.3.
#[derive(Debug, Clone, PartialEq)]
pub struct RincianHpp {
    /// Σ biaya item (bahan + sub-resep).
    pub total_bahan: Decimal,
    /// Σ biaya lain PER_BATCH.
    pub biaya_per_batch: Decimal,
    /// Σ biaya lain PER_PORSI.
    pub biaya_per_porsi: Decimal,
    pub hpp_batch: Decimal,
    pub hpp_per_porsi: Decimal,
    pub komponen: Vec<KomponenBiaya>,
}

/// Kumpulan bahan & resep di memori. Semua perhitungan berjalan di atas katalog ini,
/// sehingga simulasi cukup memakai salinannya tanpa menyentuh database.
#[derive(Debug, Clone, Default)]
pub struct Katalog {
    bahan: HashMap<i64, Bahan>,
    resep: HashMap<i64, Resep>,
}

impl Katalog {
    pub fn new() -> Self {
        Self::default()
    }

    /// Tambah atau ganti bahan (berdasarkan id).
    pub fn tambah_bahan(&mut self, bahan: Bahan) {
        self.bahan.insert(bahan.id, bahan);
    }

    /// Tambah atau ganti resep (berdasarkan id).
    pub fn tambah_resep(&mut self, resep: Resep) {
        self.resep.insert(resep.id, resep);
    }

    pub fn bahan(&self, id: i64) -> Hasil<&Bahan> {
        self.bahan
            .get(&id)
            .ok_or_else(|| TakarError::tidak_ditemukan("Bahan tidak ditemukan"))
    }

    pub fn bahan_mut(&mut self, id: i64) -> Hasil<&mut Bahan> {
        self.bahan
            .get_mut(&id)
            .ok_or_else(|| TakarError::tidak_ditemukan("Bahan tidak ditemukan"))
    }

    pub fn resep(&self, id: i64) -> Hasil<&Resep> {
        self.resep
            .get(&id)
            .ok_or_else(|| TakarError::tidak_ditemukan("Resep tidak ditemukan"))
    }

    pub fn semua_resep(&self) -> impl Iterator<Item = &Resep> {
        self.resep.values()
    }

    /// Hitung HPP sebuah resep (rumus 7.2 & 7.3).
    pub fn hitung_hpp(&self, resep_id: i64) -> Hasil<RincianHpp> {
        let mut jejak = Vec::new();
        self.hitung(resep_id, &mut jejak)
    }

    /// Pastikan resep tidak saling memakai, langsung maupun lewat resep lain.
    /// Dipanggil sebelum menyimpan perubahan resep.
    pub fn cek_siklus(&self, resep_id: i64) -> Hasil<()> {
        let mut jejak = Vec::new();
        self.telusuri_siklus(resep_id, &mut jejak)
    }

    /// Id semua resep yang memakai bahan ini, langsung maupun lewat sub-resep. Urut naik.
    pub fn resep_memakai_bahan(&self, bahan_id: i64) -> Vec<i64> {
        let mut hasil: Vec<i64> = self
            .resep
            .keys()
            .copied()
            .filter(|&id| self.memakai_bahan(id, bahan_id, &mut Vec::new()))
            .collect();
        hasil.sort_unstable();
        hasil
    }

    fn memakai_bahan(&self, resep_id: i64, bahan_id: i64, jejak: &mut Vec<i64>) -> bool {
        if jejak.contains(&resep_id) {
            return false;
        }
        let Some(resep) = self.resep.get(&resep_id) else {
            return false;
        };
        jejak.push(resep_id);
        let pakai = resep.item.iter().any(|item| match item.komponen {
            Komponen::Bahan(id) => id == bahan_id,
            Komponen::SubResep(sub) => self.memakai_bahan(sub, bahan_id, jejak),
        });
        jejak.pop();
        pakai
    }

    fn telusuri_siklus(&self, resep_id: i64, jejak: &mut Vec<i64>) -> Hasil<()> {
        if jejak.contains(&resep_id) {
            return Err(TakarError::siklus_resep());
        }
        let resep = self.resep(resep_id)?;
        jejak.push(resep_id);
        for item in &resep.item {
            if let Komponen::SubResep(sub) = item.komponen {
                self.telusuri_siklus(sub, jejak)?;
            }
        }
        jejak.pop();
        Ok(())
    }

    fn hitung(&self, resep_id: i64, jejak: &mut Vec<i64>) -> Hasil<RincianHpp> {
        if jejak.contains(&resep_id) {
            return Err(TakarError::siklus_resep());
        }
        let resep = self.resep(resep_id)?;
        resep.validasi()?;
        jejak.push(resep_id);
        let hasil = self.hitung_isi(resep, jejak);
        jejak.pop();
        hasil
    }

    fn hitung_isi(&self, resep: &Resep, jejak: &mut Vec<i64>) -> Hasil<RincianHpp> {
        // (nama, jenis, biaya sesuai basis, bagian per porsi)
        let mut baris: Vec<(String, JenisKomponen, Decimal, Decimal)> = Vec::new();
        let mut total_bahan = Decimal::ZERO;

        // 7.2 biaya item
        for item in &resep.item {
            let (nama, jenis, per_dasar) = match item.komponen {
                Komponen::Bahan(id) => {
                    let bahan = self.bahan(id)?;
                    satuan::pastikan_cocok(bahan.satuan_beli, item.satuan)?;
                    (
                        bahan.nama.clone(),
                        JenisKomponen::Bahan,
                        biaya_per_dasar(bahan)?,
                    )
                }
                Komponen::SubResep(id) => {
                    let (nama, per_dasar) = self.biaya_per_dasar_sub(id, item.satuan, jejak)?;
                    (nama, JenisKomponen::SubResep, per_dasar)
                }
            };
            let biaya = item.satuan.ke_dasar(item.jumlah) * per_dasar;
            total_bahan += biaya;
            baris.push((nama, jenis, biaya, biaya / resep.hasil_jumlah));
        }

        // 7.3 biaya lain
        let mut biaya_per_batch = Decimal::ZERO;
        let mut biaya_per_porsi = Decimal::ZERO;
        for biaya in &resep.biaya_lain {
            let nama = biaya.nama.trim().to_string();
            match biaya.basis {
                BasisBiaya::PerBatch => {
                    biaya_per_batch += biaya.nominal;
                    baris.push((
                        nama,
                        JenisKomponen::BiayaPerBatch,
                        biaya.nominal,
                        biaya.nominal / resep.hasil_jumlah,
                    ));
                }
                BasisBiaya::PerPorsi => {
                    biaya_per_porsi += biaya.nominal;
                    baris.push((
                        nama,
                        JenisKomponen::BiayaPerPorsi,
                        biaya.nominal,
                        biaya.nominal,
                    ));
                }
            }
        }

        let hpp_batch = total_bahan + biaya_per_batch;
        let hpp_per_porsi = hpp_batch / resep.hasil_jumlah + biaya_per_porsi;

        let komponen = baris
            .into_iter()
            .map(|(nama, jenis, biaya, per_porsi)| KomponenBiaya {
                persen_hpp: if hpp_per_porsi.is_zero() {
                    Decimal::ZERO
                } else {
                    per_porsi / hpp_per_porsi * Decimal::ONE_HUNDRED
                },
                nama,
                jenis,
                biaya,
                per_porsi,
            })
            .collect();

        Ok(RincianHpp {
            total_bahan,
            biaya_per_batch,
            biaya_per_porsi,
            hpp_batch,
            hpp_per_porsi,
            komponen,
        })
    }

    /// Rumus 7.2 untuk sub-resep:
    /// `biaya_per_dasar_sub = hpp_batch_sub / (hasil_jumlah_sub × faktor(hasil_satuan_sub))`.
    /// Mengembalikan (nama sub-resep, biaya per satuan dasar).
    fn biaya_per_dasar_sub(
        &self,
        sub_id: i64,
        satuan_pakai: Satuan,
        jejak: &mut Vec<i64>,
    ) -> Hasil<(String, Decimal)> {
        // Cek siklus dulu, supaya "A memakai A" dilaporkan sebagai siklus.
        if jejak.contains(&sub_id) {
            return Err(TakarError::siklus_resep());
        }
        let sub = self.resep(sub_id)?;
        let satuan_hasil = sub.satuan_hasil_terukur().ok_or_else(|| {
            TakarError::validasi(format!(
                "Resep {} belum bisa dipakai sebagai bahan: satuan hasilnya ({}) harus terukur, mis. g, ml, atau pcs",
                sub.nama.trim(),
                sub.hasil_satuan.trim()
            ))
        })?;
        if satuan_hasil.dimensi() != satuan_pakai.dimensi() {
            return Err(TakarError::new(
                KodeError::SatuanTidakCocok,
                format!(
                    "Satuan tidak cocok: resep {} menghasilkan {satuan_hasil} tapi resep memakai {satuan_pakai}",
                    sub.nama.trim()
                ),
            ));
        }
        let rincian = self.hitung(sub_id, jejak)?;
        let isi_dasar = satuan_hasil.ke_dasar(sub.hasil_jumlah);
        Ok((sub.nama.clone(), rincian.hpp_batch / isi_dasar))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::domain::model::{BiayaLain, ItemResep};
    use rust_decimal_macros::dec;

    fn bahan(id: i64, nama: &str, harga: Decimal, jumlah: Decimal, satuan: Satuan) -> Bahan {
        Bahan {
            id,
            nama: nama.into(),
            harga_beli: harga,
            jumlah_beli: jumlah,
            satuan_beli: satuan,
            susut_persen: Decimal::ZERO,
        }
    }

    fn item(komponen: Komponen, jumlah: Decimal, satuan: Satuan) -> ItemResep {
        ItemResep {
            komponen,
            jumlah,
            satuan,
        }
    }

    fn resep(id: i64, nama: &str, hasil: Decimal, satuan: &str, item: Vec<ItemResep>) -> Resep {
        Resep {
            id,
            nama: nama.into(),
            hasil_jumlah: hasil,
            hasil_satuan: satuan.into(),
            harga_jual: None,
            item,
            biaya_lain: vec![],
        }
    }

    #[test]
    fn biaya_per_dasar_dengan_susut() {
        // Tes susut 7.8: Cabai Rp40.000 / 1 kg, susut 10% → Rp44,44/g
        let mut cabai = bahan(1, "Cabai", dec!(40000), dec!(1), Satuan::Kilogram);
        cabai.susut_persen = dec!(10);
        let per_gram = biaya_per_dasar(&cabai).unwrap();
        assert_eq!(per_gram.round_dp(2), dec!(44.44));
        assert_eq!(per_gram * dec!(900), dec!(40000));
    }

    #[test]
    fn biaya_per_dasar_tanpa_susut() {
        let gula = bahan(1, "Gula halus", dec!(9000), dec!(500), Satuan::Gram);
        assert_eq!(biaya_per_dasar(&gula).unwrap(), dec!(18));
        let minyak = bahan(2, "Minyak", dec!(36000), dec!(2), Satuan::Liter);
        assert_eq!(biaya_per_dasar(&minyak).unwrap(), dec!(18));
    }

    #[test]
    fn satuan_bahan_tidak_cocok() {
        let mut k = Katalog::new();
        k.tambah_bahan(bahan(1, "Tepung", dec!(14000), dec!(1), Satuan::Kilogram));
        k.tambah_resep(resep(
            1,
            "Kue",
            dec!(1),
            "porsi",
            vec![item(Komponen::Bahan(1), dec!(100), Satuan::Mililiter)],
        ));
        let e = k.hitung_hpp(1).unwrap_err();
        assert_eq!(e.kode, KodeError::SatuanTidakCocok);
        assert_eq!(
            e.pesan,
            "Satuan tidak cocok: bahan dibeli dalam kg tapi resep memakai ml"
        );
    }

    #[test]
    fn hpp_dengan_biaya_lain_dan_rincian() {
        let mut k = Katalog::new();
        k.tambah_bahan(bahan(1, "Kopi", dec!(100000), dec!(1), Satuan::Kilogram));
        k.tambah_bahan(bahan(2, "Susu", dec!(20000), dec!(1), Satuan::Liter));
        let mut r = resep(
            1,
            "Es kopi susu",
            dec!(10),
            "cup",
            vec![
                item(Komponen::Bahan(1), dec!(150), Satuan::Gram), // 15.000
                item(Komponen::Bahan(2), dec!(1), Satuan::Liter),  // 20.000
            ],
        );
        r.biaya_lain = vec![
            BiayaLain {
                nama: "Gas".into(),
                nominal: dec!(5000),
                basis: BasisBiaya::PerBatch,
            },
            BiayaLain {
                nama: "Cup + sedotan".into(),
                nominal: dec!(1500),
                basis: BasisBiaya::PerPorsi,
            },
        ];
        k.tambah_resep(r);

        let h = k.hitung_hpp(1).unwrap();
        assert_eq!(h.total_bahan, dec!(35000));
        assert_eq!(h.biaya_per_batch, dec!(5000));
        assert_eq!(h.biaya_per_porsi, dec!(1500));
        assert_eq!(h.hpp_batch, dec!(40000));
        assert_eq!(h.hpp_per_porsi, dec!(5500));

        assert_eq!(h.komponen.len(), 4);
        let per_porsi: Vec<Decimal> = h.komponen.iter().map(|c| c.per_porsi).collect();
        assert_eq!(
            per_porsi,
            vec![dec!(1500), dec!(2000), dec!(500), dec!(1500)]
        );
        let total: Decimal = h.komponen.iter().map(|c| c.per_porsi).sum();
        assert_eq!(total, h.hpp_per_porsi);
        let total_persen: Decimal = h.komponen.iter().map(|c| c.persen_hpp).sum();
        assert_eq!(total_persen.round_dp(6), dec!(100));
        assert_eq!(h.komponen[3].jenis, JenisKomponen::BiayaPerPorsi);
    }

    #[test]
    fn resep_kosong_hpp_nol() {
        let mut k = Katalog::new();
        k.tambah_resep(resep(1, "Kosong", dec!(1), "porsi", vec![]));
        let h = k.hitung_hpp(1).unwrap();
        assert_eq!(h.hpp_per_porsi, Decimal::ZERO);
        assert!(h.komponen.is_empty());
    }

    #[test]
    fn data_tidak_ditemukan() {
        let mut k = Katalog::new();
        assert_eq!(
            k.hitung_hpp(99).unwrap_err().kode,
            KodeError::TidakDitemukan
        );
        k.tambah_resep(resep(
            1,
            "Kue",
            dec!(1),
            "porsi",
            vec![item(Komponen::Bahan(7), dec!(1), Satuan::Gram)],
        ));
        assert_eq!(k.hitung_hpp(1).unwrap_err().pesan, "Bahan tidak ditemukan");
    }

    fn katalog_sate() -> Katalog {
        let mut k = Katalog::new();
        k.tambah_bahan(bahan(1, "Kacang", dec!(30000), dec!(1), Satuan::Kilogram));
        k.tambah_bahan(bahan(
            2,
            "Gula merah",
            dec!(20000),
            dec!(1),
            Satuan::Kilogram,
        ));
        k.tambah_bahan(bahan(
            3,
            "Daging ayam",
            dec!(40000),
            dec!(1),
            Satuan::Kilogram,
        ));
        // Saus kacang: 500 g kacang (15.000) + 250 g gula merah (5.000) → 1 kg saus
        let mut saus = resep(
            10,
            "Saus kacang",
            dec!(1),
            "kg",
            vec![
                item(Komponen::Bahan(1), dec!(500), Satuan::Gram),
                item(Komponen::Bahan(2), dec!(250), Satuan::Gram),
            ],
        );
        saus.biaya_lain = vec![
            BiayaLain {
                nama: "Gas".into(),
                nominal: dec!(4000),
                basis: BasisBiaya::PerBatch,
            },
            // Biaya PER_PORSI sub-resep tidak ikut terbawa (rumus 7.2 memakai hpp_batch)
            BiayaLain {
                nama: "Toples".into(),
                nominal: dec!(3000),
                basis: BasisBiaya::PerPorsi,
            },
        ];
        k.tambah_resep(saus);
        // Sate: 1 kg ayam (40.000) + 200 g saus → 10 porsi
        k.tambah_resep(resep(
            20,
            "Sate ayam",
            dec!(10),
            "porsi",
            vec![
                item(Komponen::Bahan(3), dec!(1), Satuan::Kilogram),
                item(Komponen::SubResep(10), dec!(200), Satuan::Gram),
            ],
        ));
        k
    }

    #[test]
    fn sub_resep_dihitung_dari_hpp_batch() {
        let k = katalog_sate();
        // hpp_batch saus = 15.000 + 5.000 + 4.000 = 24.000 untuk 1000 g → Rp24/g
        assert_eq!(k.hitung_hpp(10).unwrap().hpp_batch, dec!(24000));
        let h = k.hitung_hpp(20).unwrap();
        // 40.000 + 200 × 24 = 44.800 → 4.480 per porsi
        assert_eq!(h.total_bahan, dec!(44800));
        assert_eq!(h.hpp_per_porsi, dec!(4480));
        assert_eq!(h.komponen[1].nama, "Saus kacang");
        assert_eq!(h.komponen[1].jenis, JenisKomponen::SubResep);
        assert_eq!(h.komponen[1].biaya, dec!(4800));
    }

    #[test]
    fn sub_resep_harus_terukur_dan_sedimensi() {
        let mut k = katalog_sate();
        let mut saus = k.resep(10).unwrap().clone();
        saus.hasil_satuan = "toples".into();
        k.tambah_resep(saus.clone());
        let e = k.hitung_hpp(20).unwrap_err();
        assert_eq!(e.kode, KodeError::Validasi);
        assert!(e.pesan.contains("harus terukur"));

        saus.hasil_satuan = "L".into();
        k.tambah_resep(saus);
        let e = k.hitung_hpp(20).unwrap_err();
        assert_eq!(e.kode, KodeError::SatuanTidakCocok);
        assert_eq!(
            e.pesan,
            "Satuan tidak cocok: resep Saus kacang menghasilkan L tapi resep memakai g"
        );
    }

    #[test]
    fn siklus_resep_terdeteksi() {
        let mut k = katalog_sate();
        // Saus kacang memakai Sate ayam, padahal Sate ayam memakai Saus kacang
        let mut saus = k.resep(10).unwrap().clone();
        saus.item
            .push(item(Komponen::SubResep(20), dec!(1), Satuan::Gram));
        k.tambah_resep(saus);
        let mut sate = k.resep(20).unwrap().clone();
        sate.hasil_satuan = "g".into();
        k.tambah_resep(sate);

        let e = k.hitung_hpp(20).unwrap_err();
        assert_eq!(e.kode, KodeError::SiklusResep);
        assert_eq!(e.pesan, "Resep tidak boleh saling memakai");
        assert_eq!(k.cek_siklus(10).unwrap_err().kode, KodeError::SiklusResep);
        assert_eq!(k.cek_siklus(20).unwrap_err().kode, KodeError::SiklusResep);
    }

    #[test]
    fn resep_memakai_dirinya_sendiri() {
        let mut k = Katalog::new();
        k.tambah_resep(resep(
            1,
            "Adonan",
            dec!(1),
            "toples",
            vec![item(Komponen::SubResep(1), dec!(1), Satuan::Gram)],
        ));
        assert_eq!(k.hitung_hpp(1).unwrap_err().kode, KodeError::SiklusResep);
        assert_eq!(k.cek_siklus(1).unwrap_err().kode, KodeError::SiklusResep);
    }

    #[test]
    fn sub_resep_dipakai_dua_kali_bukan_siklus() {
        let mut k = katalog_sate();
        let mut sate = k.resep(20).unwrap().clone();
        sate.item
            .push(item(Komponen::SubResep(10), dec!(100), Satuan::Gram));
        k.tambah_resep(sate);
        assert!(k.cek_siklus(20).is_ok());
        assert_eq!(k.hitung_hpp(20).unwrap().total_bahan, dec!(47200));
    }

    #[test]
    fn cari_resep_yang_memakai_bahan() {
        let k = katalog_sate();
        // Kacang dipakai Saus kacang (langsung) dan Sate ayam (lewat saus)
        assert_eq!(k.resep_memakai_bahan(1), vec![10, 20]);
        assert_eq!(k.resep_memakai_bahan(3), vec![20]);
        assert!(k.resep_memakai_bahan(99).is_empty());
    }
}
