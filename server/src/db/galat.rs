//! Laporan galat: crash aplikasi (dikirim HP) dan respons 5xx server.

use serde::Serialize;
use sqlx::mysql::MySqlPool;

use crate::error::Hasil;

/// Laporan disimpan paling lama sekian hari.
pub const HARI_SIMPAN: i64 = 30;

pub const SUMBER_APP: &str = "APP";
pub const SUMBER_SERVER: &str = "SERVER";

/// Satu laporan yang akan disimpan. Teks dipotong sesuai ukuran kolom.
#[derive(Debug, Clone, Default)]
pub struct LaporanBaru {
    pub sumber: &'static str,
    pub pesan: String,
    pub rincian: Option<String>,
    pub lokasi: Option<String>,
    pub versi_app: Option<String>,
    pub platform: Option<String>,
    pub pengguna_id: Option<i64>,
}

/// Potong teks ke `maks` karakter (bukan byte), buang spasi di ujung.
pub fn potong(teks: &str, maks: usize) -> String {
    teks.trim().chars().take(maks).collect()
}

fn potong_opsi(teks: Option<String>, maks: usize) -> Option<String> {
    teks.map(|t| potong(&t, maks)).filter(|t| !t.is_empty())
}

pub async fn simpan(pool: &MySqlPool, l: LaporanBaru) -> Hasil<()> {
    sqlx::query(
        "INSERT INTO laporan_galat (sumber, pesan, rincian, lokasi, versi_app, platform, pengguna_id) \
         VALUES (?, ?, ?, ?, ?, ?, ?)",
    )
    .bind(l.sumber)
    .bind(potong(&l.pesan, 500))
    .bind(potong_opsi(l.rincian, 8000))
    .bind(potong_opsi(l.lokasi, 200))
    .bind(potong_opsi(l.versi_app, 40))
    .bind(potong_opsi(l.platform, 40))
    .bind(l.pengguna_id)
    .execute(pool)
    .await?;
    // Sesekali buang laporan lama supaya tabel tidak tumbuh tanpa batas.
    if crate::keamanan::acak::<1>()[0] < 8 {
        sqlx::query("DELETE FROM laporan_galat WHERE dibuat_pada < DATE_SUB(UTC_TIMESTAMP(), INTERVAL ? DAY)")
            .bind(HARI_SIMPAN)
            .execute(pool)
            .await?;
    }
    Ok(())
}

#[derive(Debug, Clone, Serialize, sqlx::FromRow)]
pub struct BarisGalat {
    pub id: i64,
    pub sumber: String,
    pub pesan: String,
    pub rincian: Option<String>,
    pub lokasi: Option<String>,
    pub versi_app: Option<String>,
    pub platform: Option<String>,
    /// Email pengguna saat crash (jika sedang masuk).
    pub email: Option<String>,
    /// ISO 8601 (UTC).
    pub dibuat_pada: String,
}

/// 100 laporan terbaru, bisa disaring per sumber (`APP` / `SERVER`).
pub async fn terbaru(pool: &MySqlPool, sumber: Option<&str>) -> Hasil<Vec<BarisGalat>> {
    Ok(sqlx::query_as(
        "SELECT g.id, g.sumber, g.pesan, g.rincian, g.lokasi, g.versi_app, g.platform, p.email, \
         DATE_FORMAT(g.dibuat_pada, '%Y-%m-%dT%H:%i:%sZ') AS dibuat_pada \
         FROM laporan_galat g LEFT JOIN pengguna p ON p.id = g.pengguna_id \
         WHERE (? IS NULL OR g.sumber = ?) ORDER BY g.id DESC LIMIT 100",
    )
    .bind(sumber)
    .bind(sumber)
    .fetch_all(pool)
    .await?)
}

/// Hapus semua laporan (setelah masalahnya dibereskan).
pub async fn bersihkan(pool: &MySqlPool) -> Hasil<u64> {
    Ok(sqlx::query("DELETE FROM laporan_galat")
        .execute(pool)
        .await?
        .rows_affected())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn potong_per_karakter_bukan_byte() {
        assert_eq!(potong("  halo  ", 10), "halo");
        assert_eq!(potong("Rp1.500 ✓✓✓", 9), "Rp1.500 ✓");
        assert_eq!(potong_opsi(Some("   ".into()), 5), None);
        assert_eq!(potong_opsi(Some("abcdef".into()), 3), Some("abc".into()));
    }
}
