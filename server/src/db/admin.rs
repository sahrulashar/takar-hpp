//! Data untuk halaman admin: ringkasan, daftar pengguna, tindakan bantuan, jejak admin.

use serde::Serialize;
use sqlx::mysql::MySqlPool;

use crate::error::{Hasil, TakarError};

/// Jumlah baris per halaman daftar pengguna.
pub const PER_HALAMAN: i64 = 50;

pub async fn adalah_admin(pool: &MySqlPool, pengguna_id: i64) -> Hasil<bool> {
    let admin: Option<i8> = sqlx::query_scalar("SELECT admin FROM pengguna WHERE id = ?")
        .bind(pengguna_id)
        .fetch_optional(pool)
        .await?;
    Ok(admin == Some(1))
}

/// Lama sesi admin berlaku setelah lolos 2FA.
pub const JAM_SESI_ADMIN: i64 = 12;

/// Status admin untuk satu sesi login.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct StatusAdmin {
    pub admin: bool,
    /// 2FA sudah diaktifkan (rahasia TOTP sudah dibuat lewat perintah server).
    pub dua_faktor_aktif: bool,
    /// Sesi ini sudah memasukkan kode 2FA yang benar dan belum kedaluwarsa.
    pub terverifikasi: bool,
}

pub async fn status_admin(pool: &MySqlPool, pengguna_id: i64, hash_token: &[u8; 32]) -> Hasil<StatusAdmin> {
    let baris: Option<(i64, i64, i64)> = sqlx::query_as(
        "SELECT CAST(p.admin AS SIGNED), CAST(p.totp_rahasia IS NOT NULL AS SIGNED), \
         CAST(COALESCE(s.admin_sampai > UTC_TIMESTAMP(), 0) AS SIGNED) \
         FROM pengguna p JOIN sesi s ON s.pengguna_id = p.id \
         WHERE p.id = ? AND s.hash_token = ?",
    )
    .bind(pengguna_id)
    .bind(&hash_token[..])
    .fetch_optional(pool)
    .await?;
    let (admin, aktif, ok) = baris.unwrap_or((0, 0, 0));
    Ok(StatusAdmin {
        admin: admin != 0,
        dua_faktor_aktif: aktif != 0,
        terverifikasi: admin != 0 && aktif != 0 && ok != 0,
    })
}

/// Cocokkan kode 2FA admin; jika benar, sesi ini boleh membuka data admin selama
/// [`JAM_SESI_ADMIN`] jam. `false` jika kode salah, sudah dipakai, atau 2FA belum aktif.
pub async fn verifikasi_2fa(
    pool: &MySqlPool,
    pengguna_id: i64,
    hash_token: &[u8; 32],
    kode: &str,
    detik_unix: u64,
) -> Hasil<bool> {
    let mut tx = pool.begin().await?;
    let baris: Option<(Option<Vec<u8>>, Option<i64>)> = sqlx::query_as(
        "SELECT totp_rahasia, totp_langkah_terakhir FROM pengguna WHERE id = ? AND admin = 1 FOR UPDATE",
    )
    .bind(pengguna_id)
    .fetch_optional(&mut *tx)
    .await?;
    let Some((Some(rahasia), terakhir)) = baris else {
        return Ok(false);
    };
    let Some(langkah) = crate::keamanan::cocokkan_totp(&rahasia, kode, detik_unix, terakhir) else {
        return Ok(false);
    };
    sqlx::query("UPDATE pengguna SET totp_langkah_terakhir = ? WHERE id = ?")
        .bind(langkah as i64)
        .bind(pengguna_id)
        .execute(&mut *tx)
        .await?;
    sqlx::query(
        "UPDATE sesi SET admin_sampai = UTC_TIMESTAMP() + INTERVAL ? HOUR \
         WHERE hash_token = ? AND pengguna_id = ?",
    )
    .bind(JAM_SESI_ADMIN)
    .bind(&hash_token[..])
    .bind(pengguna_id)
    .execute(&mut *tx)
    .await?;
    tx.commit().await?;
    Ok(true)
}

/// Pasang (atau hapus, `None`) rahasia TOTP admin. Hanya lewat perintah server.
/// Semua sesi admin yang sudah lolos 2FA harus memasukkan kode baru.
pub async fn atur_totp(pool: &MySqlPool, email: &str, rahasia: Option<&[u8]>) -> Hasil<()> {
    let mut tx = pool.begin().await?;
    let id: Option<i64> = sqlx::query_scalar("SELECT id FROM pengguna WHERE email = ? FOR UPDATE")
        .bind(email)
        .fetch_optional(&mut *tx)
        .await?;
    let id = id.ok_or_else(|| TakarError::tidak_ditemukan("Email belum terdaftar"))?;
    sqlx::query("UPDATE pengguna SET totp_rahasia = ?, totp_langkah_terakhir = NULL WHERE id = ?")
        .bind(rahasia)
        .bind(id)
        .execute(&mut *tx)
        .await?;
    sqlx::query("UPDATE sesi SET admin_sampai = NULL WHERE pengguna_id = ?")
        .bind(id)
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok(())
}

/// Jadikan / cabut admin (hanya lewat perintah server).
pub async fn atur_admin(pool: &MySqlPool, email: &str, admin: bool) -> Hasil<()> {
    let hasil = sqlx::query("UPDATE pengguna SET admin = ? WHERE email = ?")
        .bind(admin)
        .bind(email)
        .execute(pool)
        .await?;
    if hasil.rows_affected() == 0 {
        // Tidak berubah juga bisa berarti nilainya sudah sama: cek emailnya ada.
        let ada: Option<i64> = sqlx::query_scalar("SELECT id FROM pengguna WHERE email = ?")
            .bind(email)
            .fetch_optional(pool)
            .await?;
        if ada.is_none() {
            return Err(TakarError::tidak_ditemukan("Email belum terdaftar"));
        }
    }
    Ok(())
}

#[derive(Debug, Clone, Serialize, sqlx::FromRow)]
pub struct Ringkasan {
    pub jumlah_pengguna: i64,
    pub baru_7_hari: i64,
    pub pro_aktif: i64,
    pub terverifikasi: i64,
    pub galat_app_24_jam: i64,
    pub galat_server_24_jam: i64,
}

pub async fn ringkasan(pool: &MySqlPool) -> Hasil<Ringkasan> {
    Ok(sqlx::query_as(
        "SELECT COUNT(*) AS jumlah_pengguna, \
         CAST(COALESCE(SUM(p.dibuat_pada > DATE_SUB(UTC_TIMESTAMP(), INTERVAL 7 DAY)), 0) AS SIGNED) AS baru_7_hari, \
         CAST(COALESCE(SUM(u.pro_sampai > UTC_TIMESTAMP()), 0) AS SIGNED) AS pro_aktif, \
         CAST(COALESCE(SUM(p.email_terverifikasi_pada IS NOT NULL), 0) AS SIGNED) AS terverifikasi, \
         (SELECT COUNT(*) FROM laporan_galat WHERE sumber = 'APP' \
            AND dibuat_pada > DATE_SUB(UTC_TIMESTAMP(), INTERVAL 1 DAY)) AS galat_app_24_jam, \
         (SELECT COUNT(*) FROM laporan_galat WHERE sumber = 'SERVER' \
            AND dibuat_pada > DATE_SUB(UTC_TIMESTAMP(), INTERVAL 1 DAY)) AS galat_server_24_jam \
         FROM pengguna p JOIN usaha u ON u.id = p.usaha_id",
    )
    .fetch_one(pool)
    .await?)
}

#[derive(Debug, Clone, sqlx::FromRow)]
pub struct BarisPengguna {
    pub id: i64,
    pub email: String,
    pub nama_usaha: String,
    pub dibuat_pada: String,
    pub terakhir_masuk: Option<String>,
    pub pro_sampai: Option<String>,
    pub pro: i64,
    pub email_terverifikasi: i64,
    pub admin: i64,
    pub jumlah_resep: i64,
    pub jumlah_bahan: i64,
}

/// Pola LIKE yang aman: `%`, `_`, dan `\` di teks cari dianggap huruf biasa.
pub fn pola_cari(cari: &str) -> String {
    let mut pola = String::from("%");
    for c in cari.trim().to_lowercase().chars().take(100) {
        if matches!(c, '%' | '_' | '\\') {
            pola.push('\\');
        }
        pola.push(c);
    }
    pola.push('%');
    pola
}

/// Kolom daftar pengguna (makro supaya SQL tetap statis lewat `concat!`).
macro_rules! kolom_pengguna {
    () => {
        "SELECT p.id, p.email, u.nama_usaha, \
     DATE_FORMAT(p.dibuat_pada, '%Y-%m-%dT%H:%i:%sZ') AS dibuat_pada, \
     DATE_FORMAT(p.terakhir_masuk, '%Y-%m-%dT%H:%i:%sZ') AS terakhir_masuk, \
     DATE_FORMAT(u.pro_sampai, '%Y-%m-%dT%H:%i:%sZ') AS pro_sampai, \
     CAST(COALESCE(u.pro_sampai > UTC_TIMESTAMP(), 0) AS SIGNED) AS pro, \
     CAST(p.email_terverifikasi_pada IS NOT NULL AS SIGNED) AS email_terverifikasi, \
     CAST(p.admin AS SIGNED) AS admin, \
     (SELECT COUNT(*) FROM resep r WHERE r.usaha_id = u.id) AS jumlah_resep, \
     (SELECT COUNT(*) FROM bahan b WHERE b.usaha_id = u.id) AS jumlah_bahan \
     FROM pengguna p JOIN usaha u ON u.id = p.usaha_id "
    };
}

/// Pengguna terbaru dulu, dicari di email & nama usaha. `halaman` mulai dari 0.
pub async fn daftar_pengguna(
    pool: &MySqlPool,
    cari: &str,
    halaman: i64,
) -> Hasil<Vec<BarisPengguna>> {
    let pola = pola_cari(cari);
    Ok(sqlx::query_as(concat!(
        kolom_pengguna!(),
        "WHERE (p.email LIKE ? OR LOWER(u.nama_usaha) LIKE ?) ORDER BY p.id DESC LIMIT ? OFFSET ?"
    ))
    .bind(&pola)
    .bind(&pola)
    .bind(PER_HALAMAN)
    .bind(halaman.clamp(0, 10_000) * PER_HALAMAN)
    .fetch_all(pool)
    .await?)
}

pub async fn satu_pengguna(pool: &MySqlPool, id: i64) -> Hasil<BarisPengguna> {
    sqlx::query_as(concat!(kolom_pengguna!(), "WHERE p.id = ?"))
        .bind(id)
        .fetch_optional(pool)
        .await?
        .ok_or_else(|| TakarError::tidak_ditemukan("Pengguna tidak ditemukan"))
}

/// Keluarkan pengguna dari semua HP (mis. HP hilang). Mengembalikan jumlah sesi.
pub async fn keluarkan_semua(pool: &MySqlPool, pengguna_id: i64) -> Hasil<u64> {
    Ok(sqlx::query("DELETE FROM sesi WHERE pengguna_id = ?")
        .bind(pengguna_id)
        .execute(pool)
        .await?
        .rows_affected())
}

pub async fn catat(
    pool: &MySqlPool,
    admin_id: i64,
    aksi: &str,
    target_email: &str,
    rincian: &str,
) -> Hasil<()> {
    sqlx::query(
        "INSERT INTO log_admin (admin_id, aksi, target_email, rincian) VALUES (?, ?, ?, ?)",
    )
    .bind(admin_id)
    .bind(aksi)
    .bind(target_email)
    .bind(crate::db::galat::potong(rincian, 200))
    .execute(pool)
    .await?;
    tracing::info!("admin #{admin_id}: {aksi} {target_email} {rincian}");
    Ok(())
}

#[derive(Debug, Clone, Serialize, sqlx::FromRow)]
pub struct BarisLog {
    pub id: i64,
    /// `None` jika akun admin sudah dihapus.
    pub admin: Option<String>,
    pub aksi: String,
    pub target_email: String,
    pub rincian: String,
    pub dibuat_pada: String,
}

pub async fn log_terbaru(pool: &MySqlPool) -> Hasil<Vec<BarisLog>> {
    Ok(sqlx::query_as(
        "SELECT l.id, p.email AS admin, l.aksi, l.target_email, l.rincian, \
         DATE_FORMAT(l.dibuat_pada, '%Y-%m-%dT%H:%i:%sZ') AS dibuat_pada \
         FROM log_admin l LEFT JOIN pengguna p ON p.id = l.admin_id \
         ORDER BY l.id DESC LIMIT 100",
    )
    .fetch_all(pool)
    .await?)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pola_cari_meloloskan_karakter_khusus() {
        assert_eq!(pola_cari(""), "%%");
        assert_eq!(pola_cari(" Ani "), "%ani%");
        assert_eq!(pola_cari("50%_a\\b"), "%50\\%\\_a\\\\b%");
    }
}
