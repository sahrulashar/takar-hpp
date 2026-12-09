//! Error Takar. Pesannya berbahasa Indonesia dan siap ditampilkan langsung di SnackBar.
//!
//! Sengaja dibuat sebagai struct (kode + pesan), bukan enum berisi data, supaya
//! nanti mudah diteruskan lewat flutter_rust_bridge tanpa dependensi tambahan di Dart.

use thiserror::Error;

/// Jenis error, supaya UI bisa bereaksi berbeda bila perlu.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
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
}

#[derive(Debug, Clone, PartialEq, Eq, Error)]
#[error("{pesan}")]
pub struct TakarError {
    pub kode: KodeError,
    pub pesan: String,
}

pub type Hasil<T> = Result<T, TakarError>;

impl TakarError {
    pub fn new(kode: KodeError, pesan: impl Into<String>) -> Self {
        Self {
            kode,
            pesan: pesan.into(),
        }
    }

    pub fn validasi(pesan: impl Into<String>) -> Self {
        Self::new(KodeError::Validasi, pesan)
    }

    pub fn tidak_ditemukan(pesan: impl Into<String>) -> Self {
        Self::new(KodeError::TidakDitemukan, pesan)
    }

    pub fn siklus_resep() -> Self {
        Self::new(KodeError::SiklusResep, "Resep tidak boleh saling memakai")
    }
}
