//! Penyimpanan di MySQL (sqlx). Fungsi publik menerima `&MySqlPool` dan membuka
//! transaksi sendiri bila mengubah lebih dari satu tabel.
//! Semua query dibatasi `usaha_id`, supaya data antar-usaha tidak tercampur.

pub mod bahan;
pub mod cadangan;
pub mod galat;
pub mod admin;
pub mod akun;
pub mod channel;
pub mod katalog;
pub mod kode_email;
pub mod resep;
pub mod usaha;

use rust_decimal::Decimal;
use sqlx::migrate::{MigrateError, Migrator};
use sqlx::mysql::{MySqlPool, MySqlPoolOptions};

use crate::error::{Hasil, KodeError, TakarError};

pub static MIGRATOR: Migrator = sqlx::migrate!("./migrations");

/// Batas atas nominal rupiah yang diterima (Rp1 triliun).
pub const RUPIAH_MAKS: i64 = 1_000_000_000_000;
/// Batas atas jumlah/kuantitas yang diterima.
pub const JUMLAH_MAKS: i64 = 1_000_000_000;

pub async fn sambung(url: &str) -> Result<MySqlPool, sqlx::Error> {
    MySqlPoolOptions::new()
        .max_connections(10)
        .connect(url)
        .await
}

pub async fn migrasi(pool: &MySqlPool) -> Result<(), MigrateError> {
    MIGRATOR.run(pool).await
}

/// Ubah pelanggaran UNIQUE (nama kembar) menjadi pesan yang ramah.
pub(crate) fn petakan_nama_kembar(e: sqlx::Error, pesan: impl Into<String>) -> TakarError {
    let kembar = e
        .as_database_error()
        .is_some_and(|d| d.is_unique_violation());
    if kembar {
        TakarError::new(KodeError::NamaSudahAda, pesan)
    } else {
        e.into()
    }
}

/// Teks wajib: di-trim, tidak boleh kosong, maksimal `maks` karakter.
pub(crate) fn teks_wajib(nilai: &str, nama_field: &str, maks: usize) -> Hasil<String> {
    let teks = nilai.trim();
    if teks.is_empty() {
        return Err(TakarError::validasi(format!("{nama_field} wajib diisi")));
    }
    if teks.chars().count() > maks {
        return Err(TakarError::validasi(format!(
            "{nama_field} maksimal {maks} karakter"
        )));
    }
    Ok(teks.to_string())
}

/// Teks opsional: di-trim, kosong menjadi `None`.
pub(crate) fn teks_opsional(
    nilai: Option<&str>,
    nama_field: &str,
    maks: usize,
) -> Hasil<Option<String>> {
    match nilai.map(str::trim) {
        None | Some("") => Ok(None),
        Some(teks) if teks.chars().count() > maks => Err(TakarError::validasi(format!(
            "{nama_field} maksimal {maks} karakter"
        ))),
        Some(teks) => Ok(Some(teks.to_string())),
    }
}

pub(crate) fn cek_rupiah(nilai: i64, nama_field: &str) -> Hasil<()> {
    if nilai > RUPIAH_MAKS {
        return Err(TakarError::validasi(format!("{nama_field} terlalu besar")));
    }
    Ok(())
}

pub(crate) fn cek_jumlah(nilai: Decimal, nama_field: &str) -> Hasil<()> {
    if nilai > Decimal::from(JUMLAH_MAKS) {
        return Err(TakarError::validasi(format!("{nama_field} terlalu besar")));
    }
    Ok(())
}
