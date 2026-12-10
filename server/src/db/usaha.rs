//! Usaha & pengaturannya (tabel `usaha`).

use rust_decimal::Decimal;
use sqlx::mysql::{MySqlConnection, MySqlPool};

use crate::db::{cek_rupiah, teks_opsional};
use crate::domain::harga::{validasi_margin, Pembulatan};
use crate::error::{Hasil, TakarError};

/// Channel jual yang dibuat untuk setiap usaha baru. Komisi 0, diisi sendiri oleh pengguna.
pub const CHANNEL_BAWAAN: [&str; 4] = ["Jual langsung", "GoFood", "GrabFood", "ShopeeFood"];

#[derive(Debug, Clone, PartialEq)]
pub struct Pengaturan {
    pub nama_usaha: String,
    pub target_margin_persen: Decimal,
    pub pembulatan: Pembulatan,
    pub biaya_tetap_bulanan: i64,
    pub onboarding_selesai: bool,
}

/// Buat usaha baru beserta channel bawaannya. Mengembalikan id usaha.
pub async fn buat(pool: &MySqlPool, nama_usaha: &str) -> Hasil<i64> {
    let mut tx = pool.begin().await?;
    let usaha_id = buat_di(&mut tx, nama_usaha).await?;
    tx.commit().await?;
    Ok(usaha_id)
}

/// Versi `buat` di dalam transaksi yang sudah ada.
pub async fn buat_di(conn: &mut MySqlConnection, nama_usaha: &str) -> Hasil<i64> {
    let nama = teks_opsional(Some(nama_usaha), "Nama usaha", 100)?.unwrap_or_default();
    let usaha_id = sqlx::query("INSERT INTO usaha (nama_usaha) VALUES (?)")
        .bind(&nama)
        .execute(&mut *conn)
        .await?
        .last_insert_id() as i64;
    isi_channel_bawaan(conn, usaha_id).await?;
    Ok(usaha_id)
}

/// Hitung ulang `pro_sampai` dari dua sumber: Pro manual (admin) dan langganan Google Play
/// yang statusnya masih memberi akses. Dipanggil setiap kali salah satunya berubah, jadi
/// refund/pembatalan di Google Play benar-benar memendekkan (atau mencabut) Pro.
pub async fn hitung_ulang_pro(conn: &mut MySqlConnection, usaha_id: i64) -> Hasil<()> {
    let [a, b, c] = crate::domain::langganan::STATUS_AKTIF;
    sqlx::query(
        "UPDATE usaha u SET u.pro_sampai = NULLIF(GREATEST( \
           COALESCE(u.pro_manual_sampai, CAST('1000-01-01 00:00:00' AS DATETIME)), \
           COALESCE((SELECT MAX(l.berlaku_sampai) FROM langganan l \
                     WHERE l.usaha_id = u.id AND l.status IN (?, ?, ?)), \
                    CAST('1000-01-01 00:00:00' AS DATETIME))), \
         CAST('1000-01-01 00:00:00' AS DATETIME)) \
         WHERE u.id = ?",
    )
    .bind(a)
    .bind(b)
    .bind(c)
    .bind(usaha_id)
    .execute(&mut *conn)
    .await?;
    Ok(())
}

/// Apakah usaha ini sedang Pro. `kunci` = kunci baris usaha sampai transaksi selesai
/// (dipakai saat menambah resep, supaya dua permintaan bersamaan tidak lolos batas).
pub async fn pro_aktif(conn: &mut MySqlConnection, usaha_id: i64, kunci: bool) -> Hasil<bool> {
    let sql = if kunci {
        "SELECT CAST(COALESCE(pro_sampai > UTC_TIMESTAMP(), 0) AS SIGNED) FROM usaha WHERE id = ? FOR UPDATE"
    } else {
        "SELECT CAST(COALESCE(pro_sampai > UTC_TIMESTAMP(), 0) AS SIGNED) FROM usaha WHERE id = ?"
    };
    let pro: Option<i64> = sqlx::query_scalar(sql)
        .bind(usaha_id)
        .fetch_optional(&mut *conn)
        .await?;
    pro.map(|p| p != 0)
        .ok_or_else(|| TakarError::tidak_ditemukan("Usaha tidak ditemukan"))
}

/// Hapus usaha beserta SEMUA datanya (resep, bahan, channel, pengguna, sesi, langganan).
pub async fn hapus_di(conn: &mut MySqlConnection, usaha_id: i64) -> Hasil<()> {
    // Item resep dulu: FK ke bahan & sub-resep tidak CASCADE.
    sqlx::query(
        "DELETE i FROM item_resep i JOIN resep r ON r.id = i.resep_id WHERE r.usaha_id = ?",
    )
    .bind(usaha_id)
    .execute(&mut *conn)
    .await?;
    sqlx::query("DELETE FROM usaha WHERE id = ?")
        .bind(usaha_id)
        .execute(&mut *conn)
        .await?;
    Ok(())
}

async fn isi_channel_bawaan(conn: &mut MySqlConnection, usaha_id: i64) -> Hasil<()> {
    for (urutan, nama) in CHANNEL_BAWAAN.iter().enumerate() {
        sqlx::query(
            "INSERT INTO channel_jual (usaha_id, nama, komisi_persen, urutan, bawaan) \
             VALUES (?, ?, 0, ?, ?)",
        )
        .bind(usaha_id)
        .bind(*nama)
        .bind(urutan as i32)
        .bind(urutan == 0)
        .execute(&mut *conn)
        .await?;
    }
    Ok(())
}


#[derive(sqlx::FromRow)]
struct BarisPengaturan {
    nama_usaha: String,
    target_margin_persen: Decimal,
    pembulatan: i32,
    biaya_tetap_bulanan: i64,
    onboarding_selesai: bool,
}

pub async fn ambil_pengaturan(pool: &MySqlPool, usaha_id: i64) -> Hasil<Pengaturan> {
    let b: BarisPengaturan = sqlx::query_as(
        "SELECT nama_usaha, target_margin_persen, pembulatan, biaya_tetap_bulanan, \
         onboarding_selesai FROM usaha WHERE id = ?",
    )
    .bind(usaha_id)
    .fetch_optional(pool)
    .await?
    .ok_or_else(|| TakarError::tidak_ditemukan("Usaha tidak ditemukan"))?;
    Ok(Pengaturan {
        nama_usaha: b.nama_usaha,
        target_margin_persen: b.target_margin_persen,
        pembulatan: Pembulatan::dari_angka(i64::from(b.pembulatan))?,
        biaya_tetap_bulanan: b.biaya_tetap_bulanan,
        onboarding_selesai: b.onboarding_selesai,
    })
}

pub async fn simpan_pengaturan(
    pool: &MySqlPool,
    usaha_id: i64,
    pengaturan: &Pengaturan,
) -> Hasil<Pengaturan> {
    let nama = teks_opsional(Some(&pengaturan.nama_usaha), "Nama usaha", 100)?.unwrap_or_default();
    validasi_margin(pengaturan.target_margin_persen)?;
    if pengaturan.biaya_tetap_bulanan < 0 {
        return Err(TakarError::validasi(
            "Biaya tetap bulanan tidak boleh minus",
        ));
    }
    cek_rupiah(pengaturan.biaya_tetap_bulanan, "Biaya tetap bulanan")?;

    let hasil = sqlx::query(
        "UPDATE usaha SET nama_usaha = ?, target_margin_persen = ?, pembulatan = ?, \
         biaya_tetap_bulanan = ?, onboarding_selesai = ? WHERE id = ?",
    )
    .bind(&nama)
    .bind(pengaturan.target_margin_persen)
    .bind(pengaturan.pembulatan.angka() as i32)
    .bind(pengaturan.biaya_tetap_bulanan)
    .bind(pengaturan.onboarding_selesai)
    .bind(usaha_id)
    .execute(pool)
    .await?;
    if hasil.rows_affected() == 0 {
        // MySQL tidak menghitung baris yang isinya tidak berubah, jadi pastikan usahanya ada.
        ambil_pengaturan(pool, usaha_id).await?;
    }
    ambil_pengaturan(pool, usaha_id).await
}

#[cfg(test)]
mod tests {
    use super::*;
    use rust_decimal_macros::dec;

    #[sqlx::test]
    async fn usaha_baru_punya_pengaturan_default_dan_channel(pool: MySqlPool) {
        let id = buat(&pool, "  Dapur Mama  ").await.unwrap();
        let p = ambil_pengaturan(&pool, id).await.unwrap();
        assert_eq!(p.nama_usaha, "Dapur Mama");
        assert_eq!(p.target_margin_persen, dec!(40));
        assert_eq!(p.pembulatan, Pembulatan::LimaRatusan);
        assert_eq!(p.biaya_tetap_bulanan, 0);
        assert!(!p.onboarding_selesai);

        let channel: Vec<(String, bool)> = sqlx::query_as(
            "SELECT nama, bawaan FROM channel_jual WHERE usaha_id = ? ORDER BY urutan",
        )
        .bind(id)
        .fetch_all(&pool)
        .await
        .unwrap();
        assert_eq!(
            channel,
            vec![
                ("Jual langsung".to_string(), true),
                ("GoFood".to_string(), false),
                ("GrabFood".to_string(), false),
                ("ShopeeFood".to_string(), false),
            ]
        );
    }

    #[sqlx::test]
    async fn simpan_dan_validasi_pengaturan(pool: MySqlPool) {
        let id = buat(&pool, "").await.unwrap();
        let mut p = ambil_pengaturan(&pool, id).await.unwrap();
        p.nama_usaha = "Kue Bu Ani".into();
        p.target_margin_persen = dec!(35.5);
        p.pembulatan = Pembulatan::Ribuan;
        p.biaya_tetap_bulanan = 1_500_000;
        p.onboarding_selesai = true;
        let disimpan = simpan_pengaturan(&pool, id, &p).await.unwrap();
        assert_eq!(disimpan, p);
        // Simpan ulang tanpa perubahan tetap berhasil
        assert_eq!(simpan_pengaturan(&pool, id, &p).await.unwrap(), p);

        p.target_margin_persen = dec!(96);
        assert!(simpan_pengaturan(&pool, id, &p).await.is_err());
        p.target_margin_persen = dec!(40);
        p.biaya_tetap_bulanan = -1;
        assert!(simpan_pengaturan(&pool, id, &p).await.is_err());

        assert!(ambil_pengaturan(&pool, 9999).await.is_err());
    }
}
