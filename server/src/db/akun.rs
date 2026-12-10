//! Akun pengguna & sesi login (tabel `pengguna`, `sesi`).
//!
//! Fungsi di sini tidak memeriksa kata sandi: itu tugas `api::akun` (lewat `keamanan`).

use sqlx::mysql::{MySqlConnection, MySqlPool};

use crate::db::usaha;
use crate::error::{Hasil, KodeError, TakarError};
use crate::keamanan::UMUR_SESI_HARI;

/// Jumlah sesi (HP) maksimal per akun. Sesi tertua dihapus jika lebih.
pub const SESI_MAKS: i64 = 10;

#[derive(Debug, Clone, PartialEq, sqlx::FromRow)]
pub struct DataMasuk {
    pub id: i64,
    pub usaha_id: i64,
    pub hash_sandi: String,
}

/// Pengguna yang sedang masuk (hasil pengecekan token).
#[derive(Debug, Clone, Copy, PartialEq, Eq, sqlx::FromRow)]
pub struct SesiAktif {
    pub pengguna_id: i64,
    pub usaha_id: i64,
}

#[derive(Debug, Clone, PartialEq, sqlx::FromRow)]
pub struct InfoAkun {
    pub email: String,
    pub id_tagihan: String,
    pub nama_usaha: String,
    /// ISO 8601 (UTC). `None` = belum pernah Pro.
    pub pro_sampai: Option<String>,
    /// 1 jika Pro masih aktif.
    pub pro: i64,
    pub jumlah_resep: i64,
    /// 1 jika email sudah diverifikasi.
    pub email_terverifikasi: i64,
    /// 1 jika pengguna ini admin.
    pub admin: i64,
}

/// Buat usaha + pengguna baru dalam satu transaksi. Mengembalikan id pengguna.
pub async fn daftar(
    pool: &MySqlPool,
    email: &str,
    hash_sandi: &str,
    id_tagihan: &str,
    nama_usaha: &str,
) -> Hasil<i64> {
    let mut tx = pool.begin().await?;
    let usaha_id = usaha::buat_di(&mut tx, nama_usaha).await?;
    let id = sqlx::query(
        "INSERT INTO pengguna (usaha_id, email, hash_sandi, id_tagihan) VALUES (?, ?, ?, ?)",
    )
    .bind(usaha_id)
    .bind(email)
    .bind(hash_sandi)
    .bind(id_tagihan)
    .execute(&mut *tx)
    .await
    .map_err(|e| {
        if e
            .as_database_error()
            .is_some_and(|d| d.is_unique_violation())
        {
            TakarError::new(
                KodeError::EmailSudahTerdaftar,
                "Email ini sudah terdaftar. Silakan masuk.",
            )
        } else {
            e.into()
        }
    })?
    .last_insert_id() as i64;
    tx.commit().await?;
    Ok(id)
}

pub async fn cari_email(pool: &MySqlPool, email: &str) -> Hasil<Option<DataMasuk>> {
    Ok(
        sqlx::query_as("SELECT id, usaha_id, hash_sandi FROM pengguna WHERE email = ?")
            .bind(email)
            .fetch_optional(pool)
            .await?,
    )
}

pub async fn hash_sandi(pool: &MySqlPool, pengguna_id: i64) -> Hasil<String> {
    sqlx::query_scalar("SELECT hash_sandi FROM pengguna WHERE id = ?")
        .bind(pengguna_id)
        .fetch_optional(pool)
        .await?
        .ok_or_else(TakarError::belum_masuk)
}

/// Simpan sesi baru (hanya hash token-nya) dan rapikan sesi lama.
pub async fn buat_sesi(pool: &MySqlPool, pengguna_id: i64, hash_token: &[u8; 32]) -> Hasil<()> {
    let mut tx = pool.begin().await?;
    sqlx::query(
        "INSERT INTO sesi (pengguna_id, hash_token, kedaluwarsa) \
         VALUES (?, ?, UTC_TIMESTAMP() + INTERVAL ? DAY)",
    )
    .bind(pengguna_id)
    .bind(&hash_token[..])
    .bind(UMUR_SESI_HARI)
    .execute(&mut *tx)
    .await?;
    sqlx::query("DELETE FROM sesi WHERE pengguna_id = ? AND kedaluwarsa <= UTC_TIMESTAMP()")
        .bind(pengguna_id)
        .execute(&mut *tx)
        .await?;
    sqlx::query("UPDATE pengguna SET terakhir_masuk = UTC_TIMESTAMP() WHERE id = ?")
        .bind(pengguna_id)
        .execute(&mut *tx)
        .await?;
    // Sisakan SESI_MAKS sesi terbaru.
    let lama: Vec<i64> = sqlx::query_scalar(
        "SELECT id FROM sesi WHERE pengguna_id = ? ORDER BY id DESC LIMIT 1000 OFFSET ?",
    )
    .bind(pengguna_id)
    .bind(SESI_MAKS)
    .fetch_all(&mut *tx)
    .await?;
    for id in lama {
        sqlx::query("DELETE FROM sesi WHERE id = ?")
            .bind(id)
            .execute(&mut *tx)
            .await?;
    }
    tx.commit().await?;
    Ok(())
}

/// Sesi yang masih berlaku untuk hash token ini.
pub async fn cek_sesi(pool: &MySqlPool, hash_token: &[u8; 32]) -> Hasil<Option<SesiAktif>> {
    Ok(sqlx::query_as(
        "SELECT p.id AS pengguna_id, p.usaha_id FROM sesi s \
         JOIN pengguna p ON p.id = s.pengguna_id \
         WHERE s.hash_token = ? AND s.kedaluwarsa > UTC_TIMESTAMP()",
    )
    .bind(&hash_token[..])
    .fetch_optional(pool)
    .await?)
}

pub async fn hapus_sesi(pool: &MySqlPool, hash_token: &[u8; 32]) -> Hasil<()> {
    sqlx::query("DELETE FROM sesi WHERE hash_token = ?")
        .bind(&hash_token[..])
        .execute(pool)
        .await?;
    Ok(())
}

/// Ganti hash kata sandi dan keluarkan semua sesi lain (HP lain harus masuk lagi).
pub async fn ganti_sandi(
    pool: &MySqlPool,
    pengguna_id: i64,
    hash_baru: &str,
    sesi_sekarang: &[u8; 32],
) -> Hasil<()> {
    let mut tx = pool.begin().await?;
    sqlx::query("UPDATE pengguna SET hash_sandi = ? WHERE id = ?")
        .bind(hash_baru)
        .bind(pengguna_id)
        .execute(&mut *tx)
        .await?;
    sqlx::query("DELETE FROM sesi WHERE pengguna_id = ? AND hash_token <> ?")
        .bind(pengguna_id)
        .bind(&sesi_sekarang[..])
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok(())
}

/// Atur ulang kata sandi lewat kode email (dalam transaksi pemanggil): semua sesi
/// dikeluarkan, dan email dianggap terverifikasi karena pemiliknya terbukti menerima kode.
pub async fn reset_sandi(tx: &mut MySqlConnection, pengguna_id: i64, hash_baru: &str) -> Hasil<()> {
    sqlx::query(
        "UPDATE pengguna SET hash_sandi = ?, \
         email_terverifikasi_pada = COALESCE(email_terverifikasi_pada, UTC_TIMESTAMP()) \
         WHERE id = ?",
    )
    .bind(hash_baru)
    .bind(pengguna_id)
    .execute(&mut *tx)
    .await?;
    sqlx::query("DELETE FROM sesi WHERE pengguna_id = ?")
        .bind(pengguna_id)
        .execute(&mut *tx)
        .await?;
    Ok(())
}

/// Tandai email terverifikasi (dalam transaksi pemanggil).
pub async fn tandai_terverifikasi(tx: &mut MySqlConnection, pengguna_id: i64) -> Hasil<()> {
    sqlx::query(
        "UPDATE pengguna SET \
         email_terverifikasi_pada = COALESCE(email_terverifikasi_pada, UTC_TIMESTAMP()) \
         WHERE id = ?",
    )
    .bind(pengguna_id)
    .execute(&mut *tx)
    .await?;
    Ok(())
}

/// Email pengguna & apakah sudah diverifikasi.
pub async fn email_dan_status(pool: &MySqlPool, pengguna_id: i64) -> Hasil<(String, bool)> {
    let (email, ok): (String, i64) = sqlx::query_as(
        "SELECT email, CAST(email_terverifikasi_pada IS NOT NULL AS SIGNED) \
         FROM pengguna WHERE id = ?",
    )
    .bind(pengguna_id)
    .fetch_optional(pool)
    .await?
    .ok_or_else(TakarError::belum_masuk)?;
    Ok((email, ok != 0))
}

/// Hapus akun beserta usaha dan SEMUA datanya.
pub async fn hapus(pool: &MySqlPool, sesi: SesiAktif) -> Hasil<()> {
    let mut tx = pool.begin().await?;
    usaha::hapus_di(&mut tx, sesi.usaha_id).await?;
    tx.commit().await?;
    Ok(())
}

pub async fn info(pool: &MySqlPool, sesi: SesiAktif) -> Hasil<InfoAkun> {
    sqlx::query_as(
        "SELECT p.email, p.id_tagihan, u.nama_usaha, \
         DATE_FORMAT(u.pro_sampai, '%Y-%m-%dT%H:%i:%sZ') AS pro_sampai, \
         CAST(COALESCE(u.pro_sampai > UTC_TIMESTAMP(), 0) AS SIGNED) AS pro, \
         (SELECT COUNT(*) FROM resep r WHERE r.usaha_id = u.id) AS jumlah_resep, \
         CAST(p.email_terverifikasi_pada IS NOT NULL AS SIGNED) AS email_terverifikasi, \
         CAST(p.admin AS SIGNED) AS admin \
         FROM pengguna p JOIN usaha u ON u.id = p.usaha_id WHERE p.id = ?",
    )
    .bind(sesi.pengguna_id)
    .fetch_optional(pool)
    .await?
    .ok_or_else(TakarError::belum_masuk)
}

/// Pindahkan usaha lama (mis. data sebelum ada login) ke akun ini. Usaha kosong
/// milik akun dihapus. Hanya lewat perintah server (`takar_server tautkan`), bukan API.
pub async fn tautkan_usaha(pool: &MySqlPool, email: &str, usaha_lama: i64) -> Hasil<()> {
    let mut tx = pool.begin().await?;
    let pengguna: Option<(i64, i64)> =
        sqlx::query_as("SELECT id, usaha_id FROM pengguna WHERE email = ? FOR UPDATE")
            .bind(email)
            .fetch_optional(&mut *tx)
            .await?;
    let (pengguna_id, usaha_sekarang) =
        pengguna.ok_or_else(|| TakarError::tidak_ditemukan("Email belum terdaftar"))?;
    if usaha_sekarang == usaha_lama {
        return Ok(());
    }
    let ada: Option<i64> = sqlx::query_scalar("SELECT id FROM usaha WHERE id = ? FOR UPDATE")
        .bind(usaha_lama)
        .fetch_optional(&mut *tx)
        .await?;
    if ada.is_none() {
        return Err(TakarError::tidak_ditemukan("Usaha tidak ditemukan"));
    }
    let pemilik: Option<i64> = sqlx::query_scalar("SELECT id FROM pengguna WHERE usaha_id = ?")
        .bind(usaha_lama)
        .fetch_optional(&mut *tx)
        .await?;
    if pemilik.is_some() {
        return Err(TakarError::validasi("Usaha itu sudah dimiliki akun lain"));
    }
    sqlx::query("UPDATE pengguna SET usaha_id = ? WHERE id = ?")
        .bind(usaha_lama)
        .bind(pengguna_id)
        .execute(&mut *tx)
        .await?;
    usaha::hapus_di(&mut tx, usaha_sekarang).await?;
    tx.commit().await?;
    Ok(())
}

/// Beri Pro manual selama `hari` hari dari sekarang (atau dari akhir Pro yang masih aktif).
/// Hanya lewat perintah server (`takar_server pro`), bukan API.
pub async fn beri_pro(pool: &MySqlPool, email: &str, hari: i64) -> Hasil<()> {
    let id = cari_email(pool, email)
        .await?
        .ok_or_else(|| TakarError::tidak_ditemukan("Email belum terdaftar"))?
        .id;
    beri_pro_id(pool, id, hari).await
}

/// Seperti [`beri_pro`], berdasarkan id pengguna (dipakai halaman admin).
/// Pemanggil memastikan penggunanya ada.
///
/// Yang diubah hanya Pro manual (`pro_manual_sampai`). `hari <= 0` mencabut Pro manual;
/// langganan Google Play yang masih aktif tetap berlaku (pencabutannya lewat refund di Play).
pub async fn beri_pro_id(pool: &MySqlPool, pengguna_id: i64, hari: i64) -> Hasil<()> {
    let mut tx = pool.begin().await?;
    let usaha_id: Option<i64> =
        sqlx::query_scalar("SELECT usaha_id FROM pengguna WHERE id = ?")
            .bind(pengguna_id)
            .fetch_optional(&mut *tx)
            .await?;
    let Some(usaha_id) = usaha_id else {
        return Err(TakarError::tidak_ditemukan("Pengguna tidak ditemukan"));
    };
    sqlx::query(
        "UPDATE usaha SET pro_manual_sampai = CASE WHEN ? <= 0 THEN NULL \
           ELSE GREATEST(COALESCE(pro_sampai, UTC_TIMESTAMP()), UTC_TIMESTAMP()) + INTERVAL ? DAY END \
         WHERE id = ?",
    )
    .bind(hari)
    .bind(hari)
    .bind(usaha_id)
    .execute(&mut *tx)
    .await?;
    usaha::hitung_ulang_pro(&mut tx, usaha_id).await?;
    tx.commit().await?;
    Ok(())
}
