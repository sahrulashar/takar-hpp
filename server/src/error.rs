//! Error Takar. Pesannya berbahasa Indonesia dan siap ditampilkan langsung di SnackBar.
//!
//! Dikirim ke aplikasi sebagai JSON: `{"kode": "VALIDASI", "pesan": "..."}`.

use serde::Serialize;
use thiserror::Error;

/// Jenis error, supaya aplikasi bisa bereaksi berbeda bila perlu.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum KodeError {
    /// Input tidak valid (harga ≤ 0, susut di luar 0–90, dst.).
    Validasi,
    /// Teks satuan tidak dikenali.
    SatuanTidakDikenal,
    /// Satuan beda dimensi, mis. berat dipakai sebagai volume.
    SatuanTidakCocok,
    /// Margin + komisi 100% atau lebih.
    MarginKomisiTerlaluBesar,
    /// Resep saling memakai (A → B → A).
    SiklusResep,
    /// Data yang dirujuk tidak ada.
    TidakDitemukan,
    /// Nama bahan/resep/channel sudah dipakai.
    NamaSudahAda,
    /// Data masih dipakai data lain, mis. bahan yang ada di resep.
    MasihDipakai,
    /// Gangguan database (detailnya hanya dicatat di log server).
    Database,
    /// Belum masuk, atau sesi sudah berakhir.
    BelumMasuk,
    /// Email atau kata sandi salah (pesan sama untuk keduanya).
    MasukGagal,
    /// Email sudah dipakai akun lain.
    EmailSudahTerdaftar,
    /// Data yang dikirim melebihi batas ukuran.
    TerlaluBesar,
    /// Terlalu banyak percobaan dalam waktu singkat.
    TerlaluBanyak,
    /// Fitur khusus Pro, atau batas paket gratis tercapai.
    KhususPro,
    /// Pembelian tidak sah / tidak aktif / bukan milik akun ini.
    PembelianTidakSah,
    /// Pembelian sudah dipakai akun lain.
    PembelianSudahDipakai,
    /// Pembayaran belum dikonfigurasi di server, atau Google Play tidak bisa dihubungi.
    PembayaranTidakTersedia,
    /// Kode email salah, kedaluwarsa, atau sudah terlalu sering ditebak.
    KodeTidakSah,
    /// Email tidak bisa dikirim (layanan email bermasalah).
    EmailGagal,
    /// Admin harus memasukkan kode 2FA (atau mengaktifkan 2FA dulu) sebelum membuka data admin.
    PerluKodeAdmin,
    /// Kesalahan tak terduga di server (mis. panic). Detailnya hanya di laporan galat.
    Internal,
}

#[derive(Debug, Clone, PartialEq, Eq, Error, Serialize)]
#[error("{pesan}")]
pub struct TakarError {
    pub kode: KodeError,
    pub pesan: String,
    /// Detail teknis untuk laporan galat server. Tidak pernah dikirim ke aplikasi.
    #[serde(skip)]
    pub rincian: Option<String>,
}

pub type Hasil<T> = Result<T, TakarError>;

impl TakarError {
    pub fn new(kode: KodeError, pesan: impl Into<String>) -> Self {
        Self {
            kode,
            pesan: pesan.into(),
            rincian: None,
        }
    }

    pub fn validasi(pesan: impl Into<String>) -> Self {
        Self::new(KodeError::Validasi, pesan)
    }

    pub fn tidak_ditemukan(pesan: impl Into<String>) -> Self {
        Self::new(KodeError::TidakDitemukan, pesan)
    }

    pub fn belum_masuk() -> Self {
        Self::new(
            KodeError::BelumMasuk,
            "Sesi kamu sudah berakhir. Silakan masuk lagi.",
        )
    }

    pub fn khusus_pro(pesan: impl Into<String>) -> Self {
        Self::new(KodeError::KhususPro, pesan)
    }

    pub fn siklus_resep() -> Self {
        Self::new(KodeError::SiklusResep, "Resep tidak boleh saling memakai")
    }
}

impl From<sqlx::Error> for TakarError {
    fn from(e: sqlx::Error) -> Self {
        tracing::error!("database: {e}");
        Self {
            rincian: Some(format!("database: {e}")),
            ..Self::new(
                KodeError::Database,
                "Gagal mengakses database. Coba lagi sebentar lagi.",
            )
        }
    }
}
