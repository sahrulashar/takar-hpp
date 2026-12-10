//! Resep beserta item & biaya lainnya (tabel `resep`, `item_resep`, `biaya_lain`).

use rust_decimal::Decimal;
use sqlx::mysql::{MySqlConnection, MySqlPool};

use crate::db::katalog;
use crate::db::{cek_jumlah, cek_rupiah, petakan_nama_kembar, teks_opsional, teks_wajib};
use crate::domain::model::{
    kategori_resmi, BasisBiaya, BiayaLain, ItemResep, Komponen, Resep, KATEGORI_RESEP,
};
use crate::domain::satuan::Satuan;
use crate::error::{Hasil, KodeError, TakarError};

/// Id sementara untuk resep yang belum disimpan (AUTO_INCREMENT MySQL tidak pernah 0).
pub const ID_DRAF: i64 = 0;

#[derive(Debug, Clone, PartialEq, sqlx::FromRow)]
pub struct InfoResep {
    pub id: i64,
    pub nama: String,
    pub kategori: String,
    pub hasil_jumlah: Decimal,
    pub hasil_satuan: String,
    pub harga_jual: Option<i64>,
    pub catatan: Option<String>,
    pub diperbarui_pada: String,
}

#[derive(Debug, Clone, PartialEq, sqlx::FromRow)]
pub struct DataItem {
    pub bahan_id: Option<i64>,
    pub sub_resep_id: Option<i64>,
    /// Nama bahan atau sub-resep.
    pub nama: String,
    pub jumlah: Decimal,
    pub satuan: String,
}

#[derive(Debug, Clone, PartialEq)]
pub struct DataResep {
    pub info: InfoResep,
    pub item: Vec<DataItem>,
    pub biaya_lain: Vec<InputBiaya>,
}

#[derive(Debug, Clone, PartialEq)]
pub struct InputItem {
    pub komponen: Komponen,
    pub jumlah: Decimal,
    pub satuan: Satuan,
}

#[derive(Debug, Clone, PartialEq)]
pub struct InputBiaya {
    pub nama: String,
    pub nominal: i64,
    pub basis: BasisBiaya,
}

#[derive(Debug, Clone, PartialEq)]
pub struct InputResep {
    pub nama: String,
    pub kategori: String,
    pub hasil_jumlah: Decimal,
    pub hasil_satuan: String,
    pub harga_jual: Option<i64>,
    pub catatan: Option<String>,
    pub item: Vec<InputItem>,
    pub biaya_lain: Vec<InputBiaya>,
}

impl InputResep {
    /// Bentuk domain dari input ini, dengan id tertentu.
    pub fn ke_domain(&self, id: i64) -> Resep {
        Resep {
            id,
            nama: self.nama.clone(),
            hasil_jumlah: self.hasil_jumlah,
            hasil_satuan: self.hasil_satuan.clone(),
            harga_jual: self.harga_jual.map(Decimal::from),
            item: self
                .item
                .iter()
                .map(|i| ItemResep {
                    komponen: i.komponen,
                    jumlah: i.jumlah,
                    satuan: i.satuan,
                })
                .collect(),
            biaya_lain: self
                .biaya_lain
                .iter()
                .map(|b| BiayaLain {
                    nama: b.nama.clone(),
                    nominal: Decimal::from(b.nominal),
                    basis: b.basis,
                })
                .collect(),
        }
    }
}

/// Rapikan & validasi input resep (tanpa cek ke database).
pub fn rapikan(input: &InputResep) -> Hasil<InputResep> {
    let mut biaya_lain = Vec::with_capacity(input.biaya_lain.len());
    for b in &input.biaya_lain {
        cek_rupiah(b.nominal, "Biaya lain")?;
        biaya_lain.push(InputBiaya {
            nama: teks_wajib(&b.nama, "Nama biaya lain", 100)?,
            nominal: b.nominal,
            basis: b.basis,
        });
    }
    for i in &input.item {
        cek_jumlah(i.jumlah, "Jumlah bahan")?;
    }
    if let Some(harga) = input.harga_jual {
        cek_rupiah(harga, "Harga jual")?;
    }
    cek_jumlah(input.hasil_jumlah, "Jumlah hasil")?;
    let rapi = InputResep {
        nama: teks_wajib(&input.nama, "Nama resep", 100)?,
        kategori: kategori_resmi(&input.kategori, &KATEGORI_RESEP)?,
        hasil_jumlah: input.hasil_jumlah,
        hasil_satuan: teks_wajib(&input.hasil_satuan, "Satuan hasil", 30)?,
        harga_jual: input.harga_jual,
        catatan: teks_opsional(input.catatan.as_deref(), "Catatan", 1000)?,
        item: input.item.clone(),
        biaya_lain,
    };
    rapi.ke_domain(ID_DRAF).validasi()?;
    Ok(rapi)
}

macro_rules! kolom_resep {
    () => {
        "id, nama, kategori, hasil_jumlah, hasil_satuan, harga_jual, catatan, \
         DATE_FORMAT(diperbarui_pada, '%Y-%m-%dT%H:%i:%sZ') AS diperbarui_pada"
    };
}

pub async fn daftar(pool: &MySqlPool, usaha_id: i64) -> Hasil<Vec<InfoResep>> {
    Ok(sqlx::query_as(concat!(
        "SELECT ",
        kolom_resep!(),
        " FROM resep WHERE usaha_id = ? ORDER BY nama, id"
    ))
    .bind(usaha_id)
    .fetch_all(pool)
    .await?)
}

/// id resep → kategori, untuk melengkapi hasil simulasi/update harga.
pub async fn peta_kategori(
    pool: &MySqlPool,
    usaha_id: i64,
) -> Hasil<std::collections::HashMap<i64, String>> {
    Ok(daftar(pool, usaha_id)
        .await?
        .into_iter()
        .map(|r| (r.id, r.kategori))
        .collect())
}

pub async fn ambil(pool: &MySqlPool, usaha_id: i64, id: i64) -> Hasil<DataResep> {
    let info: InfoResep = sqlx::query_as(concat!(
        "SELECT ",
        kolom_resep!(),
        " FROM resep WHERE id = ? AND usaha_id = ?"
    ))
    .bind(id)
    .bind(usaha_id)
    .fetch_optional(pool)
    .await?
    .ok_or_else(|| TakarError::tidak_ditemukan("Resep tidak ditemukan"))?;

    let item: Vec<DataItem> = sqlx::query_as(
        "SELECT i.bahan_id, i.sub_resep_id, COALESCE(b.nama, s.nama) AS nama, i.jumlah, i.satuan \
         FROM item_resep i \
         LEFT JOIN bahan b ON b.id = i.bahan_id \
         LEFT JOIN resep s ON s.id = i.sub_resep_id \
         WHERE i.resep_id = ? ORDER BY i.urutan, i.id",
    )
    .bind(id)
    .fetch_all(pool)
    .await?;

    let biaya: Vec<(String, i64, String)> = sqlx::query_as(
        "SELECT nama, nominal, CAST(basis AS CHAR) FROM biaya_lain \
         WHERE resep_id = ? ORDER BY urutan, id",
    )
    .bind(id)
    .fetch_all(pool)
    .await?;
    let biaya_lain = biaya
        .into_iter()
        .map(|(nama, nominal, basis)| {
            Ok(InputBiaya {
                nama,
                nominal,
                basis: basis.parse()?,
            })
        })
        .collect::<Hasil<Vec<_>>>()?;

    Ok(DataResep {
        info,
        item,
        biaya_lain,
    })
}

/// Nama resep yang memakai resep `id` sebagai sub-resep.
async fn resep_induk(conn: &mut MySqlConnection, id: i64) -> Hasil<Vec<String>> {
    Ok(sqlx::query_scalar(
        "SELECT DISTINCT r.nama FROM item_resep i JOIN resep r ON r.id = i.resep_id \
         WHERE i.sub_resep_id = ? ORDER BY r.nama",
    )
    .bind(id)
    .fetch_all(&mut *conn)
    .await?)
}

fn pesan_kembar(nama: &str) -> String {
    format!("Resep dengan nama {nama} sudah ada")
}

/// Simpan resep baru (`id = None`) atau ubah resep lama. Mengembalikan id resep.
///
/// Sebelum ditulis, resep dihitung dulu di memori: bahan/sub-resep harus ada, satuan
/// harus cocok, tidak boleh ada siklus, dan resep lain yang memakainya harus tetap bisa dihitung.
pub async fn simpan(
    pool: &MySqlPool,
    usaha_id: i64,
    id: Option<i64>,
    input: &InputResep,
) -> Hasil<i64> {
    let input = rapikan(input)?;
    let mut tx = pool.begin().await?;

    if id.is_none() {
        // Kunci baris usaha dulu supaya dua permintaan bersamaan tidak sama-sama lolos batas.
        let pro = crate::db::usaha::pro_aktif(&mut tx, usaha_id, true).await?;
        let jumlah: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM resep WHERE usaha_id = ?")
            .bind(usaha_id)
            .fetch_one(&mut *tx)
            .await?;
        crate::domain::paket::cek_tambah_resep(pro, jumlah)?;
    }

    if let Some(id) = id {
        let ada: Option<i64> =
            sqlx::query_scalar("SELECT id FROM resep WHERE id = ? AND usaha_id = ? FOR UPDATE")
                .bind(id)
                .bind(usaha_id)
                .fetch_optional(&mut *tx)
                .await?;
        if ada.is_none() {
            return Err(TakarError::tidak_ditemukan("Resep tidak ditemukan"));
        }
    }

    // Uji resep di katalog (memori) sebelum menulis ke database.
    let id_uji = id.unwrap_or(ID_DRAF);
    let mut katalog = katalog::muat_di(&mut tx, usaha_id).await?;
    katalog.tambah_resep(input.ke_domain(id_uji));
    katalog.cek_siklus(id_uji)?;
    katalog.hitung_hpp(id_uji)?;
    let induk: Vec<(i64, String)> = katalog
        .semua_resep()
        .filter(|r| {
            r.item
                .iter()
                .any(|i| i.komponen == Komponen::SubResep(id_uji))
        })
        .map(|r| (r.id, r.nama.clone()))
        .collect();
    for (induk_id, nama) in induk {
        katalog.hitung_hpp(induk_id).map_err(|e| {
            TakarError::new(
                e.kode,
                format!(
                    "Resep {nama} memakai resep ini dan jadi tidak bisa dihitung: {}",
                    e.pesan
                ),
            )
        })?;
    }

    let resep_id = match id {
        Some(id) => {
            sqlx::query(
                "UPDATE resep SET nama = ?, kategori = ?, hasil_jumlah = ?, hasil_satuan = ?, \
                 harga_jual = ?, catatan = ?, diperbarui_pada = UTC_TIMESTAMP() \
                 WHERE id = ? AND usaha_id = ?",
            )
            .bind(&input.nama)
            .bind(&input.kategori)
            .bind(input.hasil_jumlah)
            .bind(&input.hasil_satuan)
            .bind(input.harga_jual)
            .bind(&input.catatan)
            .bind(id)
            .bind(usaha_id)
            .execute(&mut *tx)
            .await
            .map_err(|e| petakan_nama_kembar(e, pesan_kembar(&input.nama)))?;
            for tabel in [
                "DELETE FROM item_resep WHERE resep_id = ?",
                "DELETE FROM biaya_lain WHERE resep_id = ?",
            ] {
                sqlx::query(tabel).bind(id).execute(&mut *tx).await?;
            }
            id
        }
        None => sqlx::query(
            "INSERT INTO resep (usaha_id, nama, kategori, hasil_jumlah, hasil_satuan, \
             harga_jual, catatan) VALUES (?, ?, ?, ?, ?, ?, ?)",
        )
        .bind(usaha_id)
        .bind(&input.nama)
        .bind(&input.kategori)
        .bind(input.hasil_jumlah)
        .bind(&input.hasil_satuan)
        .bind(input.harga_jual)
        .bind(&input.catatan)
        .execute(&mut *tx)
        .await
        .map_err(|e| petakan_nama_kembar(e, pesan_kembar(&input.nama)))?
        .last_insert_id() as i64,
    };

    for (urutan, item) in input.item.iter().enumerate() {
        let (bahan_id, sub_resep_id) = match item.komponen {
            Komponen::Bahan(b) => (Some(b), None),
            Komponen::SubResep(s) => (None, Some(s)),
        };
        sqlx::query(
            "INSERT INTO item_resep (resep_id, urutan, bahan_id, sub_resep_id, jumlah, satuan) \
             VALUES (?, ?, ?, ?, ?, ?)",
        )
        .bind(resep_id)
        .bind(urutan as i32)
        .bind(bahan_id)
        .bind(sub_resep_id)
        .bind(item.jumlah)
        .bind(item.satuan.kode())
        .execute(&mut *tx)
        .await?;
    }
    for (urutan, biaya) in input.biaya_lain.iter().enumerate() {
        sqlx::query(
            "INSERT INTO biaya_lain (resep_id, urutan, nama, nominal, basis) VALUES (?, ?, ?, ?, ?)",
        )
        .bind(resep_id)
        .bind(urutan as i32)
        .bind(&biaya.nama)
        .bind(biaya.nominal)
        .bind(biaya.basis.kode())
        .execute(&mut *tx)
        .await?;
    }

    tx.commit().await?;
    Ok(resep_id)
}

/// Hapus resep. Ditolak jika masih dipakai sebagai sub-resep.
pub async fn hapus(pool: &MySqlPool, usaha_id: i64, id: i64) -> Hasil<()> {
    let mut tx = pool.begin().await?;
    let ada: Option<i64> =
        sqlx::query_scalar("SELECT id FROM resep WHERE id = ? AND usaha_id = ? FOR UPDATE")
            .bind(id)
            .bind(usaha_id)
            .fetch_optional(&mut *tx)
            .await?;
    if ada.is_none() {
        return Err(TakarError::tidak_ditemukan("Resep tidak ditemukan"));
    }
    let induk = resep_induk(&mut tx, id).await?;
    if !induk.is_empty() {
        return Err(TakarError::new(
            KodeError::MasihDipakai,
            format!("Resep ini masih dipakai di resep: {}", induk.join(", ")),
        ));
    }
    sqlx::query("DELETE FROM resep WHERE id = ? AND usaha_id = ?")
        .bind(id)
        .bind(usaha_id)
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok(())
}

/// Ubah harga jual saja (dari bagian "Harga jual" di detail resep). `None` = kosongkan.
pub async fn ubah_harga_jual(
    pool: &MySqlPool,
    usaha_id: i64,
    id: i64,
    harga_jual: Option<i64>,
) -> Hasil<()> {
    if let Some(harga) = harga_jual {
        if harga <= 0 {
            return Err(TakarError::validasi("Harga jual harus lebih dari 0"));
        }
        cek_rupiah(harga, "Harga jual")?;
    }
    let hasil = sqlx::query(
        "UPDATE resep SET harga_jual = ?, diperbarui_pada = UTC_TIMESTAMP()          WHERE id = ? AND usaha_id = ?",
    )
    .bind(harga_jual)
    .bind(id)
    .bind(usaha_id)
    .execute(pool)
    .await?;
    if hasil.rows_affected() == 0 {
        // Bisa juga karena nilainya sama; pastikan resepnya memang ada.
        ambil(pool, usaha_id, id).await?;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::db::bahan::{self, InputBahan};
    use crate::db::usaha;
    use rust_decimal_macros::dec;

    async fn bahan_baru(pool: &MySqlPool, u: i64, nama: &str, harga: i64, satuan: Satuan) -> i64 {
        bahan::tambah(
            pool,
            u,
            &InputBahan {
                nama: nama.into(),
                kategori: "Lainnya".into(),
                harga_beli: harga,
                jumlah_beli: dec!(1),
                satuan_beli: satuan,
                nama_kemasan: None,
                susut_persen: dec!(0),
            },
        )
        .await
        .unwrap()
        .id
    }

    fn resep_input(nama: &str, item: Vec<InputItem>) -> InputResep {
        InputResep {
            nama: nama.into(),
            kategori: "kue".into(),
            hasil_jumlah: dec!(4),
            hasil_satuan: "toples".into(),
            harga_jual: Some(30_500),
            catatan: None,
            item,
            biaya_lain: vec![InputBiaya {
                nama: " Gas ".into(),
                nominal: 5_000,
                basis: BasisBiaya::PerBatch,
            }],
        }
    }

    fn pakai(komponen: Komponen, jumlah: Decimal, satuan: Satuan) -> InputItem {
        InputItem {
            komponen,
            jumlah,
            satuan,
        }
    }

    #[sqlx::test]
    async fn simpan_ambil_ubah_resep(pool: MySqlPool) {
        let u = usaha::buat(&pool, "").await.unwrap();
        let tepung = bahan_baru(&pool, u, "Tepung", 14_000, Satuan::Kilogram).await;
        let telur = bahan_baru(&pool, u, "Telur", 2_000, Satuan::Butir).await;

        let input = resep_input(
            " Nastar ",
            vec![
                pakai(Komponen::Bahan(tepung), dec!(500), Satuan::Gram),
                pakai(Komponen::Bahan(telur), dec!(3), Satuan::Butir),
            ],
        );
        let id = simpan(&pool, u, None, &input).await.unwrap();
        let r = ambil(&pool, u, id).await.unwrap();
        assert_eq!(r.info.nama, "Nastar");
        assert_eq!(r.info.kategori, "Kue");
        assert_eq!(r.info.hasil_jumlah, dec!(4));
        assert_eq!(r.info.harga_jual, Some(30_500));
        assert_eq!(r.item.len(), 2);
        assert_eq!(r.item[0].nama, "Tepung");
        assert_eq!(r.item[0].jumlah, dec!(500));
        assert_eq!(r.item[1].nama, "Telur");
        assert_eq!(r.biaya_lain[0].nama, "Gas");
        assert_eq!(r.biaya_lain[0].basis, BasisBiaya::PerBatch);

        // Ubah: item & biaya diganti seluruhnya
        let mut baru = input.clone();
        baru.item = vec![pakai(Komponen::Bahan(telur), dec!(2), Satuan::Butir)];
        baru.biaya_lain = vec![];
        baru.harga_jual = None;
        assert_eq!(simpan(&pool, u, Some(id), &baru).await.unwrap(), id);
        let r = ambil(&pool, u, id).await.unwrap();
        assert_eq!(r.item.len(), 1);
        assert!(r.biaya_lain.is_empty());
        assert_eq!(r.info.harga_jual, None);

        let hpp = katalog::muat(&pool, u)
            .await
            .unwrap()
            .hitung_hpp(id)
            .unwrap();
        assert_eq!(hpp.hpp_per_porsi, dec!(1000));
    }

    #[sqlx::test]
    async fn resep_ditolak_jika_tidak_bisa_dihitung(pool: MySqlPool) {
        let u = usaha::buat(&pool, "").await.unwrap();
        let tepung = bahan_baru(&pool, u, "Tepung", 14_000, Satuan::Kilogram).await;

        let salah_satuan = resep_input(
            "A",
            vec![pakai(Komponen::Bahan(tepung), dec!(1), Satuan::Liter)],
        );
        let e = simpan(&pool, u, None, &salah_satuan).await.unwrap_err();
        assert_eq!(e.kode, KodeError::SatuanTidakCocok);

        let bahan_hilang = resep_input(
            "B",
            vec![pakai(Komponen::Bahan(999), dec!(1), Satuan::Gram)],
        );
        assert_eq!(
            simpan(&pool, u, None, &bahan_hilang)
                .await
                .unwrap_err()
                .kode,
            KodeError::TidakDitemukan
        );

        // Bahan milik usaha lain dianggap tidak ada
        let u2 = usaha::buat(&pool, "").await.unwrap();
        let milik_lain = resep_input(
            "C",
            vec![pakai(Komponen::Bahan(tepung), dec!(1), Satuan::Gram)],
        );
        assert_eq!(
            simpan(&pool, u2, None, &milik_lain).await.unwrap_err().kode,
            KodeError::TidakDitemukan
        );

        assert!(daftar(&pool, u).await.unwrap().is_empty());
    }

    #[sqlx::test]
    async fn sub_resep_siklus_dan_hapus(pool: MySqlPool) {
        let u = usaha::buat(&pool, "").await.unwrap();
        let kacang = bahan_baru(&pool, u, "Kacang", 30_000, Satuan::Kilogram).await;

        let mut saus = resep_input(
            "Saus kacang",
            vec![pakai(Komponen::Bahan(kacang), dec!(500), Satuan::Gram)],
        );
        saus.hasil_jumlah = dec!(500);
        saus.hasil_satuan = "g".into();
        saus.biaya_lain = vec![];
        let saus_id = simpan(&pool, u, None, &saus).await.unwrap();

        let sate = resep_input(
            "Sate",
            vec![pakai(Komponen::SubResep(saus_id), dec!(100), Satuan::Gram)],
        );
        let sate_id = simpan(&pool, u, None, &sate).await.unwrap();

        // Saus memakai Sate → siklus
        let mut saus_siklus = saus.clone();
        saus_siklus
            .item
            .push(pakai(Komponen::SubResep(sate_id), dec!(1), Satuan::Gram));
        let e = simpan(&pool, u, Some(saus_id), &saus_siklus)
            .await
            .unwrap_err();
        assert_eq!(e.kode, KodeError::SiklusResep);

        // Satuan hasil saus diganti "toples" → Sate jadi tidak bisa dihitung
        let mut saus_toples = saus.clone();
        saus_toples.hasil_satuan = "toples".into();
        let e = simpan(&pool, u, Some(saus_id), &saus_toples)
            .await
            .unwrap_err();
        assert!(
            e.pesan.starts_with("Resep Sate memakai resep ini"),
            "{}",
            e.pesan
        );

        // Saus tidak bisa dihapus selama dipakai Sate
        let e = hapus(&pool, u, saus_id).await.unwrap_err();
        assert_eq!(e.kode, KodeError::MasihDipakai);
        assert_eq!(e.pesan, "Resep ini masih dipakai di resep: Sate");

        // Bahan Kacang juga tidak bisa dihapus selama dipakai
        let e = bahan::hapus(&pool, u, kacang).await.unwrap_err();
        assert_eq!(e.pesan, "Bahan ini masih dipakai di resep: Saus kacang");

        hapus(&pool, u, sate_id).await.unwrap();
        hapus(&pool, u, saus_id).await.unwrap();
        bahan::hapus(&pool, u, kacang).await.unwrap();
    }

    #[sqlx::test]
    async fn bahan_yang_dipakai_tidak_bisa_ganti_dimensi(pool: MySqlPool) {
        let u = usaha::buat(&pool, "").await.unwrap();
        let susu = bahan_baru(&pool, u, "Susu", 20_000, Satuan::Liter).await;
        simpan(
            &pool,
            u,
            None,
            &resep_input(
                "Es susu",
                vec![pakai(Komponen::Bahan(susu), dec!(200), Satuan::Mililiter)],
            ),
        )
        .await
        .unwrap();
        let mut input = bahan::ambil(&pool, u, susu).await.unwrap();
        input.satuan_beli = "kg".into();
        let e = bahan::ubah(
            &pool,
            u,
            susu,
            &InputBahan {
                nama: input.nama,
                kategori: input.kategori,
                harga_beli: input.harga_beli,
                jumlah_beli: input.jumlah_beli,
                satuan_beli: Satuan::Kilogram,
                nama_kemasan: None,
                susut_persen: dec!(0),
            },
        )
        .await
        .unwrap_err();
        assert_eq!(e.kode, KodeError::SatuanTidakCocok);
        assert!(e.pesan.contains("Es susu"));
    }

    #[sqlx::test]
    async fn nama_resep_kembar(pool: MySqlPool) {
        let u = usaha::buat(&pool, "").await.unwrap();
        simpan(&pool, u, None, &resep_input("Nastar", vec![]))
            .await
            .unwrap();
        let e = simpan(&pool, u, None, &resep_input("NASTAR", vec![]))
            .await
            .unwrap_err();
        assert_eq!(e.kode, KodeError::NamaSudahAda);
        assert_eq!(
            simpan(&pool, u, Some(9999), &resep_input("X", vec![]))
                .await
                .unwrap_err()
                .kode,
            KodeError::TidakDitemukan
        );
    }
}
