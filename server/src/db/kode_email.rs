//! Kode email 6 angka (lupa sandi & verifikasi). Hanya hash kode yang disimpan.

use sqlx::mysql::{MySqlConnection, MySqlPool};
use subtle::ConstantTimeEq;

use crate::error::Hasil;

/// Kode lupa kata sandi.
pub const RESET: &str = "RESET";
/// Kode verifikasi email.
pub const VERIFIKASI: &str = "VERIFIKASI";

/// Lama kode berlaku.
pub const MENIT_BERLAKU: i64 = 15;
/// Jeda minimal sebelum boleh meminta kode baru.
pub const DETIK_JEDA: i64 = 60;
/// Tebakan salah maksimal; setelah itu kode hangus.
pub const MAKS_PERCOBAAN: i32 = 5;

/// Simpan kode baru (menimpa kode lama untuk tujuan yang sama).
/// `false` jika kode terakhir baru dibuat kurang dari [`DETIK_JEDA`] detik lalu.
pub async fn simpan(
    pool: &MySqlPool,
    pengguna_id: i64,
    tujuan: &str,
    hash: &[u8; 32],
) -> Hasil<bool> {
    let mut tx = pool.begin().await?;
    let baru_saja: Option<i64> = sqlx::query_scalar(
        "SELECT 1 FROM kode_email WHERE pengguna_id = ? AND tujuan = ? \
         AND dibuat_pada > DATE_SUB(UTC_TIMESTAMP(), INTERVAL ? SECOND) FOR UPDATE",
    )
    .bind(pengguna_id)
    .bind(tujuan)
    .bind(DETIK_JEDA)
    .fetch_optional(&mut *tx)
    .await?;
    if baru_saja.is_some() {
        return Ok(false);
    }
    sqlx::query(
        "INSERT INTO kode_email (pengguna_id, tujuan, hash_kode, percobaan, dibuat_pada, kedaluwarsa) \
         VALUES (?, ?, ?, 0, UTC_TIMESTAMP(), DATE_ADD(UTC_TIMESTAMP(), INTERVAL ? MINUTE)) \
         ON DUPLICATE KEY UPDATE hash_kode = VALUES(hash_kode), percobaan = 0, \
         dibuat_pada = VALUES(dibuat_pada), kedaluwarsa = VALUES(kedaluwarsa)",
    )
    .bind(pengguna_id)
    .bind(tujuan)
    .bind(&hash[..])
    .bind(MENIT_BERLAKU)
    .execute(&mut *tx)
    .await?;
    tx.commit().await?;
    Ok(true)
}

#[derive(sqlx::FromRow)]
struct BarisKode {
    hash_kode: Vec<u8>,
    percobaan: i32,
    berlaku: i64,
}

/// Cocokkan kode di dalam transaksi pemanggil. Kode yang cocok langsung dihapus
/// (sekali pakai). Pemanggil wajib commit juga saat hasilnya `false`, supaya hitungan
/// tebakan salah tersimpan.
pub async fn pakai(
    tx: &mut MySqlConnection,
    pengguna_id: i64,
    tujuan: &str,
    hash: &[u8; 32],
) -> Hasil<bool> {
    let baris: Option<BarisKode> = sqlx::query_as(
        "SELECT hash_kode, percobaan, \
         CAST(kedaluwarsa > UTC_TIMESTAMP() AS SIGNED) AS berlaku \
         FROM kode_email WHERE pengguna_id = ? AND tujuan = ? FOR UPDATE",
    )
    .bind(pengguna_id)
    .bind(tujuan)
    .fetch_optional(&mut *tx)
    .await?;
    let Some(b) = baris else { return Ok(false) };

    let cocok = b.hash_kode.as_slice().ct_eq(&hash[..]).into();
    if cocok && b.berlaku != 0 && b.percobaan < MAKS_PERCOBAAN {
        sqlx::query("DELETE FROM kode_email WHERE pengguna_id = ? AND tujuan = ?")
            .bind(pengguna_id)
            .bind(tujuan)
            .execute(&mut *tx)
            .await?;
        return Ok(true);
    }
    if b.berlaku == 0 || b.percobaan + 1 >= MAKS_PERCOBAAN {
        // Kedaluwarsa atau kebanyakan salah: hanguskan.
        sqlx::query("DELETE FROM kode_email WHERE pengguna_id = ? AND tujuan = ?")
            .bind(pengguna_id)
            .bind(tujuan)
            .execute(&mut *tx)
            .await?;
    } else {
        sqlx::query(
            "UPDATE kode_email SET percobaan = percobaan + 1 WHERE pengguna_id = ? AND tujuan = ?",
        )
        .bind(pengguna_id)
        .bind(tujuan)
        .execute(&mut *tx)
        .await?;
    }
    Ok(false)
}
