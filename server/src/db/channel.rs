//! Channel jual & komisinya (tabel `channel_jual`).

use rust_decimal::Decimal;
use sqlx::mysql::MySqlPool;

use crate::db::{petakan_nama_kembar, teks_wajib};
use crate::domain::harga::validasi_komisi;
use crate::error::{Hasil, TakarError};

#[derive(Debug, Clone, PartialEq, sqlx::FromRow)]
pub struct Channel {
    pub id: i64,
    pub nama: String,
    pub komisi_persen: Decimal,
    /// Channel "Jual langsung" bawaan: tidak bisa dihapus.
    pub bawaan: bool,
}

pub async fn daftar(pool: &MySqlPool, usaha_id: i64) -> Hasil<Vec<Channel>> {
    Ok(sqlx::query_as(
        "SELECT id, nama, komisi_persen, bawaan FROM channel_jual \
         WHERE usaha_id = ? ORDER BY urutan, id",
    )
    .bind(usaha_id)
    .fetch_all(pool)
    .await?)
}

pub async fn ambil(pool: &MySqlPool, usaha_id: i64, id: i64) -> Hasil<Channel> {
    sqlx::query_as(
        "SELECT id, nama, komisi_persen, bawaan FROM channel_jual WHERE id = ? AND usaha_id = ?",
    )
    .bind(id)
    .bind(usaha_id)
    .fetch_optional(pool)
    .await?
    .ok_or_else(|| TakarError::tidak_ditemukan("Channel tidak ditemukan"))
}

pub(crate) fn rapikan(nama: &str, komisi_persen: Decimal) -> Hasil<String> {
    let nama = teks_wajib(nama, "Nama channel", 50)?;
    validasi_komisi(komisi_persen)?;
    Ok(nama)
}

fn pesan_kembar(nama: &str) -> String {
    format!("Channel dengan nama {nama} sudah ada")
}

pub async fn tambah(
    pool: &MySqlPool,
    usaha_id: i64,
    nama: &str,
    komisi_persen: Decimal,
) -> Hasil<Channel> {
    let nama = rapikan(nama, komisi_persen)?;
    let id = sqlx::query(
        "INSERT INTO channel_jual (usaha_id, nama, komisi_persen, urutan) \
         SELECT ?, ?, ?, COALESCE(MAX(urutan), -1) + 1 FROM channel_jual WHERE usaha_id = ?",
    )
    .bind(usaha_id)
    .bind(&nama)
    .bind(komisi_persen)
    .bind(usaha_id)
    .execute(pool)
    .await
    .map_err(|e| petakan_nama_kembar(e, pesan_kembar(&nama)))?
    .last_insert_id() as i64;
    ambil(pool, usaha_id, id).await
}

pub async fn ubah(
    pool: &MySqlPool,
    usaha_id: i64,
    id: i64,
    nama: &str,
    komisi_persen: Decimal,
) -> Hasil<Channel> {
    let nama = rapikan(nama, komisi_persen)?;
    ambil(pool, usaha_id, id).await?;
    sqlx::query(
        "UPDATE channel_jual SET nama = ?, komisi_persen = ? WHERE id = ? AND usaha_id = ?",
    )
    .bind(&nama)
    .bind(komisi_persen)
    .bind(id)
    .bind(usaha_id)
    .execute(pool)
    .await
    .map_err(|e| petakan_nama_kembar(e, pesan_kembar(&nama)))?;
    ambil(pool, usaha_id, id).await
}

pub async fn hapus(pool: &MySqlPool, usaha_id: i64, id: i64) -> Hasil<()> {
    let channel = ambil(pool, usaha_id, id).await?;
    if channel.bawaan {
        return Err(TakarError::validasi(format!(
            "Channel {} tidak bisa dihapus",
            channel.nama
        )));
    }
    sqlx::query("DELETE FROM channel_jual WHERE id = ? AND usaha_id = ?")
        .bind(id)
        .bind(usaha_id)
        .execute(pool)
        .await?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::db::usaha;
    use crate::error::KodeError;
    use rust_decimal_macros::dec;

    #[sqlx::test]
    async fn crud_channel(pool: MySqlPool) {
        let u = usaha::buat(&pool, "").await.unwrap();
        let tiktok = tambah(&pool, u, " TikTok Shop ", dec!(8.5)).await.unwrap();
        assert_eq!(tiktok.nama, "TikTok Shop");
        assert_eq!(tiktok.komisi_persen, dec!(8.5));
        assert!(!tiktok.bawaan);

        let semua = daftar(&pool, u).await.unwrap();
        assert_eq!(semua.len(), 5);
        assert_eq!(semua.last().unwrap().id, tiktok.id);

        let gofood = semua.iter().find(|c| c.nama == "GoFood").unwrap();
        let diubah = ubah(&pool, u, gofood.id, "GoFood", dec!(20)).await.unwrap();
        assert_eq!(diubah.komisi_persen, dec!(20));

        hapus(&pool, u, tiktok.id).await.unwrap();
        assert_eq!(daftar(&pool, u).await.unwrap().len(), 4);
        assert_eq!(
            hapus(&pool, u, tiktok.id).await.unwrap_err().kode,
            KodeError::TidakDitemukan
        );
    }

    #[sqlx::test]
    async fn aturan_channel(pool: MySqlPool) {
        let u = usaha::buat(&pool, "").await.unwrap();
        let langsung = daftar(&pool, u).await.unwrap().remove(0);
        assert!(langsung.bawaan);
        assert!(hapus(&pool, u, langsung.id).await.is_err());

        let e = tambah(&pool, u, "gofood", dec!(0)).await.unwrap_err();
        assert_eq!(e.kode, KodeError::NamaSudahAda);
        assert!(tambah(&pool, u, "Baru", dec!(100)).await.is_err());
        assert!(tambah(&pool, u, "  ", dec!(0)).await.is_err());

        // Channel usaha lain tidak bisa disentuh
        let lain = usaha::buat(&pool, "").await.unwrap();
        assert!(ubah(&pool, lain, langsung.id, "X", dec!(0)).await.is_err());
    }
}
