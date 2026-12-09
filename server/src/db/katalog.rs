//! Muat semua bahan & resep satu usaha ke `Katalog` domain, untuk dihitung di memori.

use std::collections::BTreeMap;

use rust_decimal::Decimal;
use sqlx::mysql::{MySqlConnection, MySqlPool};

use crate::domain::hpp::Katalog;
use crate::domain::model::{Bahan, BiayaLain, ItemResep, Komponen, Resep};
use crate::error::{Hasil, TakarError};

#[derive(sqlx::FromRow)]
struct BarisBahan {
    id: i64,
    nama: String,
    harga_beli: i64,
    jumlah_beli: Decimal,
    satuan_beli: String,
    susut_persen: Decimal,
}

#[derive(sqlx::FromRow)]
struct BarisResep {
    id: i64,
    nama: String,
    hasil_jumlah: Decimal,
    hasil_satuan: String,
    harga_jual: Option<i64>,
}

#[derive(sqlx::FromRow)]
struct BarisItem {
    resep_id: i64,
    bahan_id: Option<i64>,
    sub_resep_id: Option<i64>,
    jumlah: Decimal,
    satuan: String,
}

#[derive(sqlx::FromRow)]
struct BarisBiaya {
    resep_id: i64,
    nama: String,
    nominal: i64,
    basis: String,
}

pub async fn muat(pool: &MySqlPool, usaha_id: i64) -> Hasil<Katalog> {
    let mut conn = pool.acquire().await?;
    muat_di(&mut conn, usaha_id).await
}

/// Versi yang memakai koneksi/transaksi yang sudah ada.
pub async fn muat_di(conn: &mut MySqlConnection, usaha_id: i64) -> Hasil<Katalog> {
    let bahan: Vec<BarisBahan> = sqlx::query_as(
        "SELECT id, nama, harga_beli, jumlah_beli, satuan_beli, susut_persen \
         FROM bahan WHERE usaha_id = ?",
    )
    .bind(usaha_id)
    .fetch_all(&mut *conn)
    .await?;
    let resep: Vec<BarisResep> = sqlx::query_as(
        "SELECT id, nama, hasil_jumlah, hasil_satuan, harga_jual FROM resep WHERE usaha_id = ?",
    )
    .bind(usaha_id)
    .fetch_all(&mut *conn)
    .await?;
    let item: Vec<BarisItem> = sqlx::query_as(
        "SELECT i.resep_id, i.bahan_id, i.sub_resep_id, i.jumlah, i.satuan \
         FROM item_resep i JOIN resep r ON r.id = i.resep_id \
         WHERE r.usaha_id = ? ORDER BY i.resep_id, i.urutan, i.id",
    )
    .bind(usaha_id)
    .fetch_all(&mut *conn)
    .await?;
    let biaya: Vec<BarisBiaya> = sqlx::query_as(
        "SELECT b.resep_id, b.nama, b.nominal, CAST(b.basis AS CHAR) AS basis \
         FROM biaya_lain b JOIN resep r ON r.id = b.resep_id \
         WHERE r.usaha_id = ? ORDER BY b.resep_id, b.urutan, b.id",
    )
    .bind(usaha_id)
    .fetch_all(&mut *conn)
    .await?;

    let mut katalog = Katalog::new();
    for b in bahan {
        katalog.tambah_bahan(Bahan {
            id: b.id,
            nama: b.nama,
            harga_beli: Decimal::from(b.harga_beli),
            jumlah_beli: b.jumlah_beli,
            satuan_beli: b.satuan_beli.parse()?,
            susut_persen: b.susut_persen,
        });
    }

    let mut semua: BTreeMap<i64, Resep> = resep
        .into_iter()
        .map(|r| {
            (
                r.id,
                Resep {
                    id: r.id,
                    nama: r.nama,
                    hasil_jumlah: r.hasil_jumlah,
                    hasil_satuan: r.hasil_satuan,
                    harga_jual: r.harga_jual.map(Decimal::from),
                    item: Vec::new(),
                    biaya_lain: Vec::new(),
                },
            )
        })
        .collect();
    for i in item {
        let komponen = match (i.bahan_id, i.sub_resep_id) {
            (Some(b), None) => Komponen::Bahan(b),
            (None, Some(s)) => Komponen::SubResep(s),
            _ => return Err(TakarError::validasi("Data item resep tidak lengkap")),
        };
        if let Some(r) = semua.get_mut(&i.resep_id) {
            r.item.push(ItemResep {
                komponen,
                jumlah: i.jumlah,
                satuan: i.satuan.parse()?,
            });
        }
    }
    for b in biaya {
        if let Some(r) = semua.get_mut(&b.resep_id) {
            r.biaya_lain.push(BiayaLain {
                nama: b.nama,
                nominal: Decimal::from(b.nominal),
                basis: b.basis.parse()?,
            });
        }
    }
    for r in semua.into_values() {
        katalog.tambah_resep(r);
    }
    Ok(katalog)
}
