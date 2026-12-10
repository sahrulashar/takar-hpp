//! Bentuk data JSON yang dikirim/diterima aplikasi.
//!
//! Aturan angka: uang = rupiah bulat (`i64`), jumlah & persen = angka desimal (`f64`).
//! Masuk: `f64` dibulatkan 4 desimal lalu menjadi `Decimal`. Keluar: persen dibulatkan 2 desimal.

use rust_decimal::prelude::ToPrimitive;
use rust_decimal::Decimal;
use std::collections::HashMap;

use serde::{Deserialize, Serialize};

use crate::db::bahan::{DataBahan, InputBahan, RiwayatHarga};
use crate::db::channel::Channel;
use crate::db::resep::{DataItem, DataResep, InputBiaya, InputItem, InputResep};
use crate::db::usaha::Pengaturan;
use crate::domain::angka::{dari_f64, ke_persen, ke_rupiah};
use crate::domain::harga::{AnalisisHarga, Pembulatan};
use crate::domain::hpp::{JenisKomponen, RincianHpp};
use crate::domain::model::{BasisBiaya, Komponen};
use crate::domain::simulasi::DampakResep;
use crate::domain::status::StatusMargin;
use crate::domain::tren::Kenaikan;
use crate::error::{Hasil, TakarError};

/// Jumlah (`Decimal` 4 desimal dari database) → angka JSON.
pub(crate) fn angka(nilai: Decimal) -> f64 {
    nilai.normalize().to_f64().unwrap_or(0.0)
}

// ---------- Referensi ----------

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct SatuanDto {
    pub kode: String,
    /// "berat", "volume", atau "jumlah"
    pub dimensi: String,
    pub satuan_dasar: String,
    /// Satuan rumah tangga (sdm, sdt, gelas) yang nilainya perkiraan, ditandai "≈" di UI.
    pub perkiraan: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ReferensiDto {
    pub satuan: Vec<SatuanDto>,
    pub kategori_bahan: Vec<String>,
    pub kategori_resep: Vec<String>,
}

// ---------- Pengaturan & channel ----------

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct PengaturanDto {
    pub nama_usaha: String,
    pub target_margin_persen: f64,
    /// 100, 500, atau 1000
    pub pembulatan: i64,
    pub biaya_tetap_bulanan: i64,
    pub onboarding_selesai: bool,
}

impl From<&Pengaturan> for PengaturanDto {
    fn from(p: &Pengaturan) -> Self {
        Self {
            nama_usaha: p.nama_usaha.clone(),
            target_margin_persen: ke_persen(p.target_margin_persen),
            pembulatan: p.pembulatan.angka(),
            biaya_tetap_bulanan: p.biaya_tetap_bulanan,
            onboarding_selesai: p.onboarding_selesai,
        }
    }
}

impl TryFrom<PengaturanDto> for Pengaturan {
    type Error = TakarError;
    fn try_from(d: PengaturanDto) -> Hasil<Self> {
        Ok(Self {
            nama_usaha: d.nama_usaha,
            target_margin_persen: dari_f64(d.target_margin_persen, "Target margin")?,
            pembulatan: Pembulatan::dari_angka(d.pembulatan)?,
            biaya_tetap_bulanan: d.biaya_tetap_bulanan,
            onboarding_selesai: d.onboarding_selesai,
        })
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ChannelDto {
    pub id: i64,
    pub nama: String,
    pub komisi_persen: f64,
    pub bawaan: bool,
}

impl From<&Channel> for ChannelDto {
    fn from(c: &Channel) -> Self {
        Self {
            id: c.id,
            nama: c.nama.clone(),
            komisi_persen: ke_persen(c.komisi_persen),
            bawaan: c.bawaan,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct InputChannelDto {
    pub nama: String,
    #[serde(default)]
    pub komisi_persen: f64,
}

// ---------- Bahan ----------

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct BahanDto {
    pub id: i64,
    pub nama: String,
    pub kategori: String,
    pub harga_beli: i64,
    pub jumlah_beli: f64,
    pub satuan_beli: String,
    pub nama_kemasan: Option<String>,
    pub susut_persen: f64,
    /// ISO 8601 (UTC)
    pub diperbarui_pada: String,
}

impl From<&DataBahan> for BahanDto {
    fn from(b: &DataBahan) -> Self {
        Self {
            id: b.id,
            nama: b.nama.clone(),
            kategori: b.kategori.clone(),
            harga_beli: b.harga_beli,
            jumlah_beli: angka(b.jumlah_beli),
            satuan_beli: b.satuan_beli.clone(),
            nama_kemasan: b.nama_kemasan.clone(),
            susut_persen: angka(b.susut_persen),
            diperbarui_pada: b.diperbarui_pada.clone(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct InputBahanDto {
    pub nama: String,
    pub kategori: String,
    pub harga_beli: i64,
    pub jumlah_beli: f64,
    pub satuan_beli: String,
    #[serde(default)]
    pub nama_kemasan: Option<String>,
    #[serde(default)]
    pub susut_persen: f64,
}

impl TryFrom<InputBahanDto> for InputBahan {
    type Error = TakarError;
    fn try_from(d: InputBahanDto) -> Hasil<Self> {
        Ok(Self {
            nama: d.nama,
            kategori: d.kategori,
            harga_beli: d.harga_beli,
            jumlah_beli: dari_f64(d.jumlah_beli, "Jumlah beli")?,
            satuan_beli: d.satuan_beli.parse()?,
            nama_kemasan: d.nama_kemasan,
            susut_persen: dari_f64(d.susut_persen, "Susut")?,
        })
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct RiwayatHargaDto {
    pub id: i64,
    pub harga_beli: i64,
    pub jumlah_beli: f64,
    pub satuan_beli: String,
    pub tanggal: String,
}

impl From<&RiwayatHarga> for RiwayatHargaDto {
    fn from(r: &RiwayatHarga) -> Self {
        Self {
            id: r.id,
            harga_beli: r.harga_beli,
            jumlah_beli: angka(r.jumlah_beli),
            satuan_beli: r.satuan_beli.clone(),
            tanggal: r.tanggal.clone(),
        }
    }
}

// ---------- Resep ----------

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct BiayaLainDto {
    pub nama: String,
    pub nominal: i64,
    /// "PER_BATCH" atau "PER_PORSI"
    pub basis: BasisBiaya,
}

impl From<&InputBiaya> for BiayaLainDto {
    fn from(b: &InputBiaya) -> Self {
        Self {
            nama: b.nama.clone(),
            nominal: b.nominal,
            basis: b.basis,
        }
    }
}

impl From<BiayaLainDto> for InputBiaya {
    fn from(d: BiayaLainDto) -> Self {
        Self {
            nama: d.nama,
            nominal: d.nominal,
            basis: d.basis,
        }
    }
}

/// Isi resep: tepat salah satu dari `bahan_id` / `sub_resep_id` terisi.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct InputItemDto {
    #[serde(default)]
    pub bahan_id: Option<i64>,
    #[serde(default)]
    pub sub_resep_id: Option<i64>,
    pub jumlah: f64,
    pub satuan: String,
}

impl TryFrom<InputItemDto> for InputItem {
    type Error = TakarError;
    fn try_from(d: InputItemDto) -> Hasil<Self> {
        let komponen = match (d.bahan_id, d.sub_resep_id) {
            (Some(b), None) => Komponen::Bahan(b),
            (None, Some(s)) => Komponen::SubResep(s),
            _ => {
                return Err(TakarError::validasi(
                    "Setiap baris resep harus berisi satu bahan atau satu sub-resep",
                ))
            }
        };
        Ok(Self {
            komponen,
            jumlah: dari_f64(d.jumlah, "Jumlah bahan")?,
            satuan: d.satuan.parse()?,
        })
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct InputResepDto {
    pub nama: String,
    pub kategori: String,
    pub hasil_jumlah: f64,
    pub hasil_satuan: String,
    #[serde(default)]
    pub harga_jual: Option<i64>,
    #[serde(default)]
    pub catatan: Option<String>,
    #[serde(default)]
    pub item: Vec<InputItemDto>,
    #[serde(default)]
    pub biaya_lain: Vec<BiayaLainDto>,
}

impl TryFrom<InputResepDto> for InputResep {
    type Error = TakarError;
    fn try_from(d: InputResepDto) -> Hasil<Self> {
        Ok(Self {
            nama: d.nama,
            kategori: d.kategori,
            hasil_jumlah: dari_f64(d.hasil_jumlah, "Jumlah hasil")?,
            hasil_satuan: d.hasil_satuan,
            harga_jual: d.harga_jual,
            catatan: d.catatan,
            item: d
                .item
                .into_iter()
                .map(InputItem::try_from)
                .collect::<Hasil<_>>()?,
            biaya_lain: d.biaya_lain.into_iter().map(InputBiaya::from).collect(),
        })
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ItemResepDto {
    pub bahan_id: Option<i64>,
    pub sub_resep_id: Option<i64>,
    /// Nama bahan atau sub-resep
    pub nama: String,
    pub jumlah: f64,
    pub satuan: String,
}

impl From<&DataItem> for ItemResepDto {
    fn from(i: &DataItem) -> Self {
        Self {
            bahan_id: i.bahan_id,
            sub_resep_id: i.sub_resep_id,
            nama: i.nama.clone(),
            jumlah: angka(i.jumlah),
            satuan: i.satuan.clone(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ResepDto {
    pub id: i64,
    pub nama: String,
    pub kategori: String,
    pub hasil_jumlah: f64,
    pub hasil_satuan: String,
    pub harga_jual: Option<i64>,
    pub catatan: Option<String>,
    pub diperbarui_pada: String,
    pub item: Vec<ItemResepDto>,
    pub biaya_lain: Vec<BiayaLainDto>,
}

impl From<&DataResep> for ResepDto {
    fn from(r: &DataResep) -> Self {
        Self {
            id: r.info.id,
            nama: r.info.nama.clone(),
            kategori: r.info.kategori.clone(),
            hasil_jumlah: angka(r.info.hasil_jumlah),
            hasil_satuan: r.info.hasil_satuan.clone(),
            harga_jual: r.info.harga_jual,
            catatan: r.info.catatan.clone(),
            diperbarui_pada: r.info.diperbarui_pada.clone(),
            item: r.item.iter().map(ItemResepDto::from).collect(),
            biaya_lain: r.biaya_lain.iter().map(BiayaLainDto::from).collect(),
        }
    }
}

/// Satu kartu di daftar resep.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct RingkasanResepDto {
    pub id: i64,
    pub nama: String,
    pub kategori: String,
    pub hasil_jumlah: f64,
    pub hasil_satuan: String,
    pub harga_jual: Option<i64>,
    /// `None` jika HPP gagal dihitung (lihat `galat`).
    pub hpp_per_porsi: Option<i64>,
    /// "AMAN", "TIPIS", "RUGI", atau "BELUM_ADA_HARGA"
    pub status: StatusMargin,
    /// Margin aktual jual langsung (komisi 0%). `None` jika belum ada harga jual.
    pub margin_aktual_persen: Option<f64>,
    pub galat: Option<String>,
}

// ---------- Kalkulasi ----------

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct KomponenBiayaDto {
    pub nama: String,
    /// "BAHAN", "SUB_RESEP", "BIAYA_PER_BATCH", atau "BIAYA_PER_PORSI"
    pub jenis: JenisKomponen,
    /// Per batch untuk bahan/sub-resep/biaya per batch; per porsi untuk biaya per porsi.
    pub biaya: i64,
    pub per_porsi: i64,
    pub persen_hpp: f64,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct RincianHppDto {
    pub total_bahan: i64,
    pub biaya_per_batch: i64,
    pub biaya_per_porsi: i64,
    pub hpp_batch: i64,
    pub hpp_per_porsi: i64,
    pub komponen: Vec<KomponenBiayaDto>,
}

impl TryFrom<&RincianHpp> for RincianHppDto {
    type Error = TakarError;
    fn try_from(r: &RincianHpp) -> Hasil<Self> {
        Ok(Self {
            total_bahan: ke_rupiah(r.total_bahan)?,
            biaya_per_batch: ke_rupiah(r.biaya_per_batch)?,
            biaya_per_porsi: ke_rupiah(r.biaya_per_porsi)?,
            hpp_batch: ke_rupiah(r.hpp_batch)?,
            hpp_per_porsi: ke_rupiah(r.hpp_per_porsi)?,
            komponen: r
                .komponen
                .iter()
                .map(|k| {
                    Ok(KomponenBiayaDto {
                        nama: k.nama.clone(),
                        jenis: k.jenis,
                        biaya: ke_rupiah(k.biaya)?,
                        per_porsi: ke_rupiah(k.per_porsi)?,
                        persen_hpp: ke_persen(k.persen_hpp),
                    })
                })
                .collect::<Hasil<_>>()?,
        })
    }
}

/// Hitung HPP resep yang sedang diedit (belum disimpan).
/// Hasil `POST /api/hitung/biaya-bahan`.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct BiayaBahanDto {
    /// Rupiah per [`satuan`](Self::satuan), dibulatkan 2 desimal (hanya untuk tampilan).
    pub biaya_per_satuan: f64,
    /// "gram", "ml", atau satuan hitungan (mis. "butir").
    pub satuan: String,
}

/// Hasil `POST /api/hitung/hpp-draf`: rincian HPP + status margin jual langsung.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct HppDrafDto {
    #[serde(flatten)]
    pub rincian: RincianHppDto,
    /// "AMAN", "TIPIS", "RUGI", atau "BELUM_ADA_HARGA"
    pub status: StatusMargin,
    /// Margin aktual jual langsung (komisi 0%). `None` jika belum ada harga jual.
    pub margin_aktual_persen: Option<f64>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct HitungDrafDto {
    /// Isi jika sedang mengedit resep yang sudah ada.
    #[serde(default)]
    pub resep_id: Option<i64>,
    pub resep: InputResepDto,
}

// ---------- Harga jual & channel ----------

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct AnalisisHargaDto {
    pub potongan_komisi: i64,
    pub untung_per_porsi: i64,
    pub margin_aktual_persen: f64,
    pub food_cost_persen: f64,
}

impl TryFrom<&AnalisisHarga> for AnalisisHargaDto {
    type Error = TakarError;
    fn try_from(a: &AnalisisHarga) -> Hasil<Self> {
        Ok(Self {
            potongan_komisi: ke_rupiah(a.potongan_komisi)?,
            untung_per_porsi: ke_rupiah(a.untung_per_porsi)?,
            margin_aktual_persen: ke_persen(a.margin_aktual_persen),
            food_cost_persen: ke_persen(a.food_cost_persen),
        })
    }
}

/// Satu baris tabel "harga saran per channel".
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct HargaChannelDto {
    pub id: i64,
    pub nama: String,
    pub komisi_persen: f64,
    pub bawaan: bool,
    /// `None` jika tidak bisa dihitung (lihat `galat`), mis. margin + komisi ≥ 100%.
    pub harga_saran: Option<i64>,
    /// Untung bersih per porsi jika dijual di harga saran (sudah dipotong komisi).
    pub untung_per_porsi: Option<i64>,
    pub galat: Option<String>,
}

/// Bagian "Harga jual" di detail resep.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct HargaResepDto {
    pub resep_id: i64,
    pub nama: String,
    pub hasil_jumlah: f64,
    pub hasil_satuan: String,
    pub hpp_per_porsi: i64,
    pub target_margin_persen: f64,
    pub pembulatan: i64,
    /// Harga yang dianalisis: dari parameter `harga_jual` jika ada, kalau tidak yang tersimpan.
    pub harga_jual: Option<i64>,
    pub harga_jual_tersimpan: Option<i64>,
    /// Analisis harga jual untuk jual langsung (komisi 0%). `None` jika belum ada harga.
    pub analisis: Option<AnalisisHargaDto>,
    pub status: StatusMargin,
    pub channel: Vec<HargaChannelDto>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ParamHargaDto {
    #[serde(default)]
    pub harga_jual: Option<i64>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct InputHargaJualDto {
    pub harga_jual: Option<i64>,
}

// ---------- Dashboard ----------

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct BahanNaikDto {
    pub bahan_id: i64,
    pub nama: String,
    pub kategori: String,
    /// Harga awal, disetarakan ke kemasan terbaru.
    pub harga_lama: i64,
    pub harga_baru: i64,
    pub jumlah_beli: f64,
    pub satuan_beli: String,
    pub persen_naik: f64,
}

impl BahanNaikDto {
    pub fn dari(bahan_id: i64, nama: &str, kategori: &str, k: &Kenaikan) -> Hasil<Self> {
        Ok(Self {
            bahan_id,
            nama: nama.to_string(),
            kategori: kategori.to_string(),
            harga_lama: ke_rupiah(k.harga_lama)?,
            harga_baru: ke_rupiah(k.harga_baru)?,
            jumlah_beli: angka(k.jumlah_beli),
            satuan_beli: k.satuan_beli.kode().to_string(),
            persen_naik: ke_persen(k.persen),
        })
    }
}

/// Resep yang perlu perhatian beserta penyebab yang paling mungkin.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ResepPerhatianDto {
    #[serde(flatten)]
    pub resep: RingkasanResepDto,
    /// Mis. "Mentega naik 25%": bahan yang naik terbanyak dan dipakai resep ini.
    /// `None` jika tidak ada bahan resep ini yang naik.
    pub alasan: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct DashboardDto {
    pub nama_usaha: String,
    pub jumlah_bahan: usize,
    pub jumlah_resep: usize,
    pub jumlah_aman: usize,
    pub jumlah_tipis: usize,
    pub jumlah_rugi: usize,
    pub jumlah_belum_ada_harga: usize,
    pub target_margin_persen: f64,
    /// Rata-rata margin aktual resep yang sudah punya harga jual. `None` jika belum ada.
    pub margin_rata_rata_persen: Option<f64>,
    /// Margin beberapa resep (maks. 5, urut naik) untuk grafik batang kecil.
    pub contoh_margin: Vec<f64>,
    /// Resep RUGI lalu TIPIS.
    pub perlu_perhatian: Vec<ResepPerhatianDto>,
    /// Bahan yang harganya naik dalam 7 hari terakhir, kenaikan terbesar dulu.
    pub bahan_naik: Vec<BahanNaikDto>,
}

// ---------- Update harga massal ----------

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct HargaBahanDto {
    pub bahan_id: i64,
    pub harga_beli: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct InputHargaMassalDto {
    pub perubahan: Vec<HargaBahanDto>,
    /// `true`: hitung dampaknya saja, tidak ada yang disimpan.
    #[serde(default)]
    pub pratinjau: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct DampakResepDto {
    pub resep_id: i64,
    pub nama: String,
    pub kategori: String,
    pub hpp_lama: i64,
    pub hpp_baru: i64,
    pub margin_lama: Option<f64>,
    pub margin_baru: Option<f64>,
    pub status_lama: StatusMargin,
    pub status_baru: StatusMargin,
}

impl DampakResepDto {
    /// `kategori`: id resep → kategori (untuk ikon di layar).
    pub fn dari(d: &DampakResep, kategori: &HashMap<i64, String>) -> Hasil<Self> {
        Ok(Self {
            resep_id: d.resep_id,
            nama: d.nama.clone(),
            kategori: kategori.get(&d.resep_id).cloned().unwrap_or_default(),
            hpp_lama: ke_rupiah(d.hpp_lama)?,
            hpp_baru: ke_rupiah(d.hpp_baru)?,
            margin_lama: d.margin_lama.map(ke_persen),
            margin_baru: d.margin_baru.map(ke_persen),
            status_lama: d.status_lama,
            status_baru: d.status_baru,
        })
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct HasilHargaMassalDto {
    pub jumlah_diubah: usize,
    /// Resep yang HPP-nya berubah karena update ini, urut nama.
    pub resep: Vec<DampakResepDto>,
}

// ---------- BEP (balik modal) ----------

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct ParamBepDto {
    /// Default: biaya tetap bulanan di pengaturan.
    #[serde(default)]
    pub biaya_tetap: Option<i64>,
    /// Default: 26.
    #[serde(default)]
    pub hari_buka: Option<u32>,
    /// Default: harga jual tersimpan resep.
    #[serde(default)]
    pub harga_jual: Option<i64>,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum StatusBep {
    BalikModal,
    /// Harga jual ≤ HPP: "Tidak akan balik modal di harga ini".
    TidakBalikModal,
    /// Resep belum punya harga jual.
    BelumAdaHarga,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct BepDto {
    pub resep_id: i64,
    pub nama: String,
    pub kategori: String,
    pub hasil_satuan: String,
    pub hpp_per_porsi: i64,
    pub harga_jual: Option<i64>,
    pub biaya_tetap_bulanan: i64,
    pub hari_buka: u32,
    pub status: StatusBep,
    /// `harga_jual − hpp_per_porsi`, dibulatkan ke rupiah. `None` jika belum ada harga.
    pub kontribusi_per_porsi: Option<i64>,
    /// Hanya terisi jika status BALIK_MODAL.
    pub porsi_per_bulan: Option<i64>,
    pub porsi_per_hari: Option<i64>,
    pub omzet_per_bulan: Option<i64>,
}

// ---------- Simulasi ----------

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ParamSimulasiDto {
    pub bahan_id: i64,
    /// Mis. 20 = naik 20%, -10 = turun 10%.
    pub persen: f64,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct SimulasiDto {
    pub bahan: BahanDto,
    pub persen: f64,
    /// Harga beli setelah perubahan (untuk `jumlah_beli` yang sama), dibulatkan ke rupiah.
    pub harga_baru: i64,
    /// Resep yang memakai bahan ini (langsung / lewat sub-resep), urut nama.
    pub resep: Vec<DampakResepDto>,
}
