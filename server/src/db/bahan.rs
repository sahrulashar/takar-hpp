//! Bahan & riwayat harganya (tabel `bahan`, `riwayat_harga`).

use rust_decimal::Decimal;
use sqlx::mysql::{MySqlConnection, MySqlPool};

use crate::db::{cek_jumlah, cek_rupiah, petakan_nama_kembar, teks_opsional, teks_wajib};
use crate::domain::model::{kategori_resmi, Bahan, KATEGORI_BAHAN};
use crate::domain::satuan::Satuan;
use crate::error::{Hasil, KodeError, TakarError};

macro_rules! kolom_bahan {
    () => {
        "id, nama, kategori, harga_beli, jumlah_beli, satuan_beli, nama_kemasan, susut_persen, \
         DATE_FORMAT(diperbarui_pada, '%Y-%m-%dT%H:%i:%sZ') AS diperbarui_pada"
    };
}

#[derive(Debug, Clone, PartialEq, sqlx::FromRow)]
pub struct DataBahan {
    pub id: i64,
    pub nama: String,
    pub kategori: String,
    pub harga_beli: i64,
    pub jumlah_beli: Decimal,
    pub satuan_beli: String,
    pub nama_kemasan: Option<String>,
    pub susut_persen: Decimal,
    /// ISO 8601 (UTC), mis. "2026-12-10T08:30:00Z".
    pub diperbarui_pada: String,
}

impl DataBahan {
    pub fn ke_domain(&self) -> Hasil<Bahan> {
        Ok(Bahan {
            id: self.id,
            nama: self.nama.clone(),
            harga_beli: Decimal::from(self.harga_beli),
            jumlah_beli: self.jumlah_beli,
            satuan_beli: self.satuan_beli.parse()?,
            susut_persen: self.susut_persen,
        })
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct InputBahan {
    pub nama: String,
    pub kategori: String,
    pub harga_beli: i64,
    pub jumlah_beli: Decimal,
    pub satuan_beli: Satuan,
    pub nama_kemasan: Option<String>,
    pub susut_persen: Decimal,
}

#[derive(Debug, Clone, PartialEq, sqlx::FromRow)]
pub struct RiwayatHarga {
    pub id: i64,
    pub harga_beli: i64,
    pub jumlah_beli: Decimal,
    pub satuan_beli: String,
    pub tanggal: String,
}

/// Rapikan & validasi input. Rust adalah penentu akhir validasi.
pub(crate) fn rapikan(input: &InputBahan) -> Hasil<InputBahan> {
    let rapi = InputBahan {
        nama: teks_wajib(&input.nama, "Nama bahan", 100)?,
        kategori: kategori_resmi(&input.kategori, &KATEGORI_BAHAN)?,
        harga_beli: input.harga_beli,
        jumlah_beli: input.jumlah_beli,
        satuan_beli: input.satuan_beli,
        nama_kemasan: teks_opsional(input.nama_kemasan.as_deref(), "Nama kemasan", 50)?,
        susut_persen: input.susut_persen,
    };
    Bahan {
        id: 0,
        nama: rapi.nama.clone(),
        harga_beli: Decimal::from(rapi.harga_beli),
        jumlah_beli: rapi.jumlah_beli,
        satuan_beli: rapi.satuan_beli,
        susut_persen: rapi.susut_persen,
    }
    .validasi()?;
    cek_rupiah(rapi.harga_beli, "Harga beli")?;
    cek_jumlah(rapi.jumlah_beli, "Jumlah beli")?;
    Ok(rapi)
}

fn pesan_kembar(nama: &str) -> String {
    format!("Bahan dengan nama {nama} sudah ada")
}

pub async fn daftar(pool: &MySqlPool, usaha_id: i64) -> Hasil<Vec<DataBahan>> {
    Ok(sqlx::query_as(concat!(
        "SELECT ",
        kolom_bahan!(),
        " FROM bahan WHERE usaha_id = ? ORDER BY nama, id"
    ))
    .bind(usaha_id)
    .fetch_all(pool)
    .await?)
}

pub async fn ambil(pool: &MySqlPool, usaha_id: i64, id: i64) -> Hasil<DataBahan> {
    sqlx::query_as(concat!(
        "SELECT ",
        kolom_bahan!(),
        " FROM bahan WHERE id = ? AND usaha_id = ?"
    ))
    .bind(id)
    .bind(usaha_id)
    .fetch_optional(pool)
    .await?
    .ok_or_else(|| TakarError::tidak_ditemukan("Bahan tidak ditemukan"))
}

async fn catat_riwayat(conn: &mut MySqlConnection, bahan_id: i64, input: &InputBahan) -> Hasil<()> {
    sqlx::query(
        "INSERT INTO riwayat_harga (bahan_id, harga_beli, jumlah_beli, satuan_beli) \
         VALUES (?, ?, ?, ?)",
    )
    .bind(bahan_id)
    .bind(input.harga_beli)
    .bind(input.jumlah_beli)
    .bind(input.satuan_beli.kode())
    .execute(&mut *conn)
    .await?;
    Ok(())
}

/// Nama resep yang memakai bahan ini secara langsung.
async fn resep_pemakai(conn: &mut MySqlConnection, bahan_id: i64) -> Hasil<Vec<String>> {
    Ok(sqlx::query_scalar(
        "SELECT DISTINCT r.nama FROM item_resep i JOIN resep r ON r.id = i.resep_id \
         WHERE i.bahan_id = ? ORDER BY r.nama",
    )
    .bind(bahan_id)
    .fetch_all(&mut *conn)
    .await?)
}

/// Tambah bahan baru. Harga awalnya juga dicatat di riwayat harga.
pub async fn tambah(pool: &MySqlPool, usaha_id: i64, input: &InputBahan) -> Hasil<DataBahan> {
    let input = rapikan(input)?;
    let mut tx = pool.begin().await?;
    let id = sqlx::query(
        "INSERT INTO bahan (usaha_id, nama, kategori, harga_beli, jumlah_beli, satuan_beli, \
         nama_kemasan, susut_persen) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
    )
    .bind(usaha_id)
    .bind(&input.nama)
    .bind(&input.kategori)
    .bind(input.harga_beli)
    .bind(input.jumlah_beli)
    .bind(input.satuan_beli.kode())
    .bind(&input.nama_kemasan)
    .bind(input.susut_persen)
    .execute(&mut *tx)
    .await
    .map_err(|e| petakan_nama_kembar(e, pesan_kembar(&input.nama)))?
    .last_insert_id() as i64;
    catat_riwayat(&mut tx, id, &input).await?;
    tx.commit().await?;
    ambil(pool, usaha_id, id).await
}

#[derive(sqlx::FromRow)]
struct HargaLama {
    harga_beli: i64,
    jumlah_beli: Decimal,
    satuan_beli: String,
}

/// Ubah bahan. Jika harga, jumlah, atau satuan beli berubah, riwayat harga bertambah satu baris.
pub async fn ubah(
    pool: &MySqlPool,
    usaha_id: i64,
    id: i64,
    input: &InputBahan,
) -> Hasil<DataBahan> {
    let input = rapikan(input)?;
    let mut tx = pool.begin().await?;
    let lama: HargaLama = sqlx::query_as(
        "SELECT harga_beli, jumlah_beli, satuan_beli FROM bahan \
         WHERE id = ? AND usaha_id = ? FOR UPDATE",
    )
    .bind(id)
    .bind(usaha_id)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| TakarError::tidak_ditemukan("Bahan tidak ditemukan"))?;

    let satuan_lama: Satuan = lama.satuan_beli.parse()?;
    if satuan_lama.dimensi() != input.satuan_beli.dimensi() {
        let pemakai = resep_pemakai(&mut tx, id).await?;
        if !pemakai.is_empty() {
            return Err(TakarError::new(
                KodeError::SatuanTidakCocok,
                format!(
                    "Satuan beli tidak bisa diganti dari {satuan_lama} ke {} karena bahan ini dipakai di resep: {}",
                    input.satuan_beli,
                    pemakai.join(", ")
                ),
            ));
        }
    }

    sqlx::query(
        "UPDATE bahan SET nama = ?, kategori = ?, harga_beli = ?, jumlah_beli = ?, \
         satuan_beli = ?, nama_kemasan = ?, susut_persen = ?, diperbarui_pada = UTC_TIMESTAMP() \
         WHERE id = ? AND usaha_id = ?",
    )
    .bind(&input.nama)
    .bind(&input.kategori)
    .bind(input.harga_beli)
    .bind(input.jumlah_beli)
    .bind(input.satuan_beli.kode())
    .bind(&input.nama_kemasan)
    .bind(input.susut_persen)
    .bind(id)
    .bind(usaha_id)
    .execute(&mut *tx)
    .await
    .map_err(|e| petakan_nama_kembar(e, pesan_kembar(&input.nama)))?;

    let harga_berubah = lama.harga_beli != input.harga_beli
        || lama.jumlah_beli != input.jumlah_beli
        || satuan_lama != input.satuan_beli;
    if harga_berubah {
        catat_riwayat(&mut tx, id, &input).await?;
    }
    tx.commit().await?;
    ambil(pool, usaha_id, id).await
}

/// Hapus bahan. Ditolak jika masih dipakai resep.
pub async fn hapus(pool: &MySqlPool, usaha_id: i64, id: i64) -> Hasil<()> {
    let mut tx = pool.begin().await?;
    let ada: Option<i64> =
        sqlx::query_scalar("SELECT id FROM bahan WHERE id = ? AND usaha_id = ? FOR UPDATE")
            .bind(id)
            .bind(usaha_id)
            .fetch_optional(&mut *tx)
            .await?;
    if ada.is_none() {
        return Err(TakarError::tidak_ditemukan("Bahan tidak ditemukan"));
    }
    let pemakai = resep_pemakai(&mut tx, id).await?;
    if !pemakai.is_empty() {
        return Err(TakarError::new(
            KodeError::MasihDipakai,
            format!("Bahan ini masih dipakai di resep: {}", pemakai.join(", ")),
        ));
    }
    sqlx::query("DELETE FROM bahan WHERE id = ? AND usaha_id = ?")
        .bind(id)
        .bind(usaha_id)
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok(())
}

/// Riwayat harga sebuah bahan, terbaru dulu.
pub async fn riwayat(pool: &MySqlPool, usaha_id: i64, id: i64) -> Hasil<Vec<RiwayatHarga>> {
    riwayat_terbatas(pool, usaha_id, id, None).await
}

/// Riwayat harga; dengan `hari`, hanya `hari` terakhir (harga terbaru selalu ikut).
pub async fn riwayat_terbatas(
    pool: &MySqlPool,
    usaha_id: i64,
    id: i64,
    hari: Option<i64>,
) -> Hasil<Vec<RiwayatHarga>> {
    ambil(pool, usaha_id, id).await?;
    macro_rules! kolom {
        () => {
            "SELECT id, harga_beli, jumlah_beli, satuan_beli, \
             DATE_FORMAT(tanggal, '%Y-%m-%dT%H:%i:%sZ') AS tanggal \
             FROM riwayat_harga WHERE bahan_id = ? "
        };
    }
    let q = match hari {
        None => sqlx::query_as(concat!(kolom!(), "ORDER BY tanggal DESC, id DESC")).bind(id),
        Some(h) => sqlx::query_as(concat!(
            kolom!(),
            "AND (tanggal >= UTC_TIMESTAMP() - INTERVAL ? DAY OR id = (SELECT id FROM riwayat_harga \
             WHERE bahan_id = ? ORDER BY tanggal DESC, id DESC LIMIT 1)) \
             ORDER BY tanggal DESC, id DESC"
        ))
        .bind(id)
        .bind(h)
        .bind(id),
    };
    Ok(q.fetch_all(pool).await?)
}

/// Satu baris riwayat harga beserta nama bahannya (untuk tren di dashboard).
#[derive(Debug, Clone, PartialEq, sqlx::FromRow)]
pub struct RiwayatUsaha {
    pub bahan_id: i64,
    pub nama: String,
    pub kategori: String,
    pub harga_beli: i64,
    pub jumlah_beli: Decimal,
    pub satuan_beli: String,
    /// 1 jika dicatat dalam `hari` terakhir.
    pub dalam_jendela: i64,
}

/// Semua riwayat harga bahan milik usaha, urut per bahan dari yang paling lama.
pub async fn riwayat_usaha(pool: &MySqlPool, usaha_id: i64, hari: i64) -> Hasil<Vec<RiwayatUsaha>> {
    Ok(sqlx::query_as(
        "SELECT r.bahan_id, b.nama, b.kategori, r.harga_beli, r.jumlah_beli, r.satuan_beli,          CAST(r.tanggal >= UTC_TIMESTAMP() - INTERVAL ? DAY AS SIGNED) AS dalam_jendela          FROM riwayat_harga r JOIN bahan b ON b.id = r.bahan_id          WHERE b.usaha_id = ? ORDER BY r.bahan_id, r.tanggal, r.id",
    )
    .bind(hari)
    .bind(usaha_id)
    .fetch_all(pool)
    .await?)
}

/// Ubah harga beli banyak bahan sekaligus (ukuran kemasan tetap). Dipanggil di dalam
/// transaksi milik pemanggil. Riwayat dicatat untuk setiap harga yang benar-benar berubah.
/// Mengembalikan jumlah bahan yang harganya berubah.
pub async fn ubah_harga_massal(
    conn: &mut MySqlConnection,
    usaha_id: i64,
    perubahan: &[(i64, i64)],
) -> Hasil<usize> {
    let mut dilihat = std::collections::HashSet::new();
    if let Some((id, _)) = perubahan.iter().find(|(id, _)| !dilihat.insert(*id)) {
        return Err(TakarError::validasi(format!(
            "Bahan dengan id {id} dikirim lebih dari sekali"
        )));
    }
    let mut berubah = 0;
    for &(id, harga) in perubahan {
        let lama: Option<(String, i64, Decimal, String)> = sqlx::query_as(
            "SELECT nama, harga_beli, jumlah_beli, satuan_beli FROM bahan              WHERE id = ? AND usaha_id = ? FOR UPDATE",
        )
        .bind(id)
        .bind(usaha_id)
        .fetch_optional(&mut *conn)
        .await?;
        let (nama, harga_lama, jumlah_beli, satuan_beli) =
            lama.ok_or_else(|| TakarError::tidak_ditemukan("Bahan tidak ditemukan"))?;
        if harga <= 0 {
            return Err(TakarError::validasi(format!(
                "Harga {nama} harus lebih dari 0"
            )));
        }
        cek_rupiah(harga, &format!("Harga {nama}"))?;
        if harga == harga_lama {
            continue;
        }
        sqlx::query(
            "UPDATE bahan SET harga_beli = ?, diperbarui_pada = UTC_TIMESTAMP()              WHERE id = ? AND usaha_id = ?",
        )
        .bind(harga)
        .bind(id)
        .bind(usaha_id)
        .execute(&mut *conn)
        .await?;
        sqlx::query(
            "INSERT INTO riwayat_harga (bahan_id, harga_beli, jumlah_beli, satuan_beli)              VALUES (?, ?, ?, ?)",
        )
        .bind(id)
        .bind(harga)
        .bind(jumlah_beli)
        .bind(&satuan_beli)
        .execute(&mut *conn)
        .await?;
        berubah += 1;
    }
    Ok(berubah)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::db::usaha;
    use rust_decimal_macros::dec;

    fn mentega() -> InputBahan {
        InputBahan {
            nama: " Mentega ".into(),
            kategori: "minyak & lemak".into(),
            harga_beli: 80_000,
            jumlah_beli: dec!(1),
            satuan_beli: Satuan::Kilogram,
            nama_kemasan: Some("  ".into()),
            susut_persen: dec!(0),
        }
    }

    #[sqlx::test]
    async fn tambah_dan_ambil(pool: MySqlPool) {
        let u = usaha::buat(&pool, "").await.unwrap();
        let b = tambah(&pool, u, &mentega()).await.unwrap();
        assert_eq!(b.nama, "Mentega");
        assert_eq!(b.kategori, "Minyak & Lemak");
        assert_eq!(b.harga_beli, 80_000);
        assert_eq!(b.jumlah_beli, dec!(1));
        assert_eq!(b.satuan_beli, "kg");
        assert_eq!(b.nama_kemasan, None);
        assert!(b.diperbarui_pada.ends_with('Z'));
        assert_eq!(ambil(&pool, u, b.id).await.unwrap(), b);
        assert_eq!(b.ke_domain().unwrap().satuan_beli, Satuan::Kilogram);

        let r = riwayat(&pool, u, b.id).await.unwrap();
        assert_eq!(r.len(), 1);
        assert_eq!(r[0].harga_beli, 80_000);
    }

    #[sqlx::test]
    async fn nama_kembar_tanpa_peduli_huruf_besar(pool: MySqlPool) {
        let u = usaha::buat(&pool, "").await.unwrap();
        tambah(&pool, u, &mentega()).await.unwrap();
        let mut lagi = mentega();
        lagi.nama = "MENTEGA".into();
        let e = tambah(&pool, u, &lagi).await.unwrap_err();
        assert_eq!(e.kode, KodeError::NamaSudahAda);
        assert_eq!(e.pesan, "Bahan dengan nama MENTEGA sudah ada");

        // Usaha lain boleh punya nama yang sama
        let u2 = usaha::buat(&pool, "").await.unwrap();
        assert!(tambah(&pool, u2, &mentega()).await.is_ok());
    }

    #[sqlx::test]
    async fn validasi_input(pool: MySqlPool) {
        let u = usaha::buat(&pool, "").await.unwrap();
        let mut b = mentega();
        b.harga_beli = 0;
        assert_eq!(
            tambah(&pool, u, &b).await.unwrap_err().kode,
            KodeError::Validasi
        );
        let mut b = mentega();
        b.susut_persen = dec!(91);
        assert!(tambah(&pool, u, &b).await.is_err());
        let mut b = mentega();
        b.kategori = "Elektronik".into();
        assert!(tambah(&pool, u, &b).await.is_err());
        let mut b = mentega();
        b.harga_beli = crate::db::RUPIAH_MAKS + 1;
        assert!(tambah(&pool, u, &b).await.is_err());
        assert!(daftar(&pool, u).await.unwrap().is_empty());
    }

    #[sqlx::test]
    async fn ubah_mencatat_riwayat_hanya_jika_harga_berubah(pool: MySqlPool) {
        let u = usaha::buat(&pool, "").await.unwrap();
        let b = tambah(&pool, u, &mentega()).await.unwrap();

        let mut input = mentega();
        input.kategori = "Lainnya".into();
        ubah(&pool, u, b.id, &input).await.unwrap();
        assert_eq!(riwayat(&pool, u, b.id).await.unwrap().len(), 1);

        input.harga_beli = 100_000;
        let baru = ubah(&pool, u, b.id, &input).await.unwrap();
        assert_eq!(baru.harga_beli, 100_000);
        assert_eq!(baru.kategori, "Lainnya");
        let r = riwayat(&pool, u, b.id).await.unwrap();
        assert_eq!(r.len(), 2);
        assert_eq!(r[0].harga_beli, 100_000);
        assert_eq!(r[1].harga_beli, 80_000);
    }

    #[sqlx::test]
    async fn daftar_urut_nama_dan_terpisah_per_usaha(pool: MySqlPool) {
        let u = usaha::buat(&pool, "").await.unwrap();
        let u2 = usaha::buat(&pool, "").await.unwrap();
        for nama in ["Telur", "cabai", "Mentega"] {
            let mut b = mentega();
            b.nama = nama.into();
            tambah(&pool, u, &b).await.unwrap();
        }
        let nama: Vec<String> = daftar(&pool, u)
            .await
            .unwrap()
            .into_iter()
            .map(|b| b.nama)
            .collect();
        assert_eq!(nama, vec!["cabai", "Mentega", "Telur"]);
        assert!(daftar(&pool, u2).await.unwrap().is_empty());

        let id = daftar(&pool, u).await.unwrap()[0].id;
        assert_eq!(
            ambil(&pool, u2, id).await.unwrap_err().kode,
            KodeError::TidakDitemukan
        );
        assert!(hapus(&pool, u2, id).await.is_err());
    }

    #[sqlx::test]
    async fn hapus_bahan(pool: MySqlPool) {
        let u = usaha::buat(&pool, "").await.unwrap();
        let b = tambah(&pool, u, &mentega()).await.unwrap();
        hapus(&pool, u, b.id).await.unwrap();
        assert!(ambil(&pool, u, b.id).await.is_err());
        assert_eq!(
            hapus(&pool, u, b.id).await.unwrap_err().kode,
            KodeError::TidakDitemukan
        );
    }

    #[sqlx::test]
    async fn update_harga_massal(pool: MySqlPool) {
        let u = usaha::buat(&pool, "").await.unwrap();
        let m = tambah(&pool, u, &mentega()).await.unwrap();
        let mut gula = mentega();
        gula.nama = "Gula".into();
        gula.harga_beli = 15_000;
        let g = tambah(&pool, u, &gula).await.unwrap();

        let mut tx = pool.begin().await.unwrap();
        // gula tidak berubah → tidak dihitung, tidak menambah riwayat
        let n = ubah_harga_massal(&mut tx, u, &[(m.id, 100_000), (g.id, 15_000)])
            .await
            .unwrap();
        tx.commit().await.unwrap();
        assert_eq!(n, 1);
        assert_eq!(ambil(&pool, u, m.id).await.unwrap().harga_beli, 100_000);
        assert_eq!(riwayat(&pool, u, m.id).await.unwrap().len(), 2);
        assert_eq!(riwayat(&pool, u, g.id).await.unwrap().len(), 1);

        let r = riwayat_usaha(&pool, u, 7).await.unwrap();
        assert_eq!(r.len(), 3);
        assert!(r.iter().all(|x| x.dalam_jendela == 1));
        // 8 hari lalu tidak masuk jendela 7 hari
        sqlx::query("UPDATE riwayat_harga SET tanggal = UTC_TIMESTAMP() - INTERVAL 8 DAY WHERE bahan_id = ?")
            .bind(g.id)
            .execute(&pool)
            .await
            .unwrap();
        let r = riwayat_usaha(&pool, u, 7).await.unwrap();
        assert_eq!(r.iter().filter(|x| x.dalam_jendela == 0).count(), 1);

        // Validasi: harga 0, bahan usaha lain, id ganda. Semua dibatalkan.
        let lain = usaha::buat(&pool, "").await.unwrap();
        for perubahan in [
            vec![(m.id, 0)],
            vec![(m.id, 90_000), (g.id, -5)],
            vec![(m.id, 90_000), (m.id, 95_000)],
        ] {
            let mut tx = pool.begin().await.unwrap();
            assert!(ubah_harga_massal(&mut tx, u, &perubahan).await.is_err());
        }
        let mut tx = pool.begin().await.unwrap();
        let e = ubah_harga_massal(&mut tx, lain, &[(m.id, 90_000)])
            .await
            .unwrap_err();
        assert_eq!(e.kode, KodeError::TidakDitemukan);
        drop(tx);
        assert_eq!(ambil(&pool, u, m.id).await.unwrap().harga_beli, 100_000);
    }
}
