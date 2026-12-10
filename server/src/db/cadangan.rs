//! Cadangan (backup) & pemulihan seluruh data satu usaha dalam satu berkas JSON.
//!
//! Pemulihan **mengganti** semua data usaha. Isi berkas divalidasi penuh di memori
//! (aturan yang sama dengan input biasa + HPP setiap resep harus bisa dihitung)
//! sebelum ada yang ditulis, lalu semuanya ditulis dalam satu transaksi.

use std::collections::{HashMap, HashSet};

use rust_decimal::Decimal;
use serde::{Deserialize, Serialize};
use sqlx::mysql::{MySqlConnection, MySqlPool};

use crate::db::{bahan, channel, petakan_nama_kembar, resep, teks_opsional};
use crate::domain::harga::{validasi_margin, Pembulatan};
use crate::domain::hpp::Katalog;
use crate::domain::model::{BasisBiaya, Komponen};
use crate::domain::satuan::Satuan;
use crate::error::{Hasil, TakarError};

/// Penanda berkas cadangan Takar.
pub const FORMAT: &str = "takar-cadangan";
/// Versi format berkas. Naikkan jika bentuknya berubah.
pub const VERSI: u32 = 1;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Cadangan {
    pub format: String,
    pub versi: u32,
    /// ISO 8601 (UTC).
    pub dibuat_pada: String,
    pub pengaturan: CadanganPengaturan,
    pub channel: Vec<CadanganChannel>,
    pub bahan: Vec<CadanganBahan>,
    pub resep: Vec<CadanganResep>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, sqlx::FromRow)]
pub struct CadanganPengaturan {
    pub nama_usaha: String,
    pub target_margin_persen: Decimal,
    pub pembulatan: i32,
    pub biaya_tetap_bulanan: i64,
    pub onboarding_selesai: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, sqlx::FromRow)]
pub struct CadanganChannel {
    pub nama: String,
    pub komisi_persen: Decimal,
    #[serde(default)]
    pub bawaan: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, sqlx::FromRow)]
pub struct CadanganBahan {
    /// Id di berkas, hanya untuk menghubungkan item resep. Id baru dibuat saat dipulihkan.
    pub id: i64,
    pub nama: String,
    pub kategori: String,
    pub harga_beli: i64,
    pub jumlah_beli: Decimal,
    pub satuan_beli: String,
    pub nama_kemasan: Option<String>,
    pub susut_persen: Decimal,
    pub diperbarui_pada: String,
    #[sqlx(skip)]
    #[serde(default)]
    pub riwayat: Vec<CadanganRiwayat>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, sqlx::FromRow)]
pub struct CadanganRiwayat {
    #[serde(skip)]
    pub bahan_id: i64,
    pub harga_beli: i64,
    pub jumlah_beli: Decimal,
    pub satuan_beli: String,
    pub tanggal: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, sqlx::FromRow)]
pub struct CadanganResep {
    pub id: i64,
    pub nama: String,
    pub kategori: String,
    pub hasil_jumlah: Decimal,
    pub hasil_satuan: String,
    pub harga_jual: Option<i64>,
    pub catatan: Option<String>,
    pub diperbarui_pada: String,
    #[sqlx(skip)]
    #[serde(default)]
    pub item: Vec<CadanganItem>,
    #[sqlx(skip)]
    #[serde(default)]
    pub biaya_lain: Vec<CadanganBiaya>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, sqlx::FromRow)]
pub struct CadanganItem {
    #[serde(skip)]
    pub resep_id: i64,
    pub bahan_id: Option<i64>,
    pub sub_resep_id: Option<i64>,
    pub jumlah: Decimal,
    pub satuan: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, sqlx::FromRow)]
pub struct CadanganBiaya {
    #[serde(skip)]
    pub resep_id: i64,
    pub nama: String,
    pub nominal: i64,
    /// PER_BATCH atau PER_PORSI
    pub basis: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub struct Ringkasan {
    pub bahan: usize,
    pub resep: usize,
    pub channel: usize,
}

/// Format tanggal ISO 8601 untuk DATE_FORMAT / STR_TO_DATE.
macro_rules! tgl {
    () => {
        "'%Y-%m-%dT%H:%i:%sZ'"
    };
}

/// Ambil seluruh data usaha sebagai cadangan.
pub async fn ekspor(pool: &MySqlPool, usaha_id: i64) -> Hasil<Cadangan> {
    let mut conn = pool.acquire().await?;
    let conn = &mut *conn;

    let pengaturan: CadanganPengaturan = sqlx::query_as(
        "SELECT nama_usaha, target_margin_persen, pembulatan, biaya_tetap_bulanan, \
         onboarding_selesai FROM usaha WHERE id = ?",
    )
    .bind(usaha_id)
    .fetch_optional(&mut *conn)
    .await?
    .ok_or_else(|| TakarError::tidak_ditemukan("Usaha tidak ditemukan"))?;

    let channel: Vec<CadanganChannel> = sqlx::query_as(
        "SELECT nama, komisi_persen, bawaan FROM channel_jual \
         WHERE usaha_id = ? ORDER BY urutan, id",
    )
    .bind(usaha_id)
    .fetch_all(&mut *conn)
    .await?;

    let mut bahan: Vec<CadanganBahan> = sqlx::query_as(concat!(
        "SELECT id, nama, kategori, harga_beli, jumlah_beli, satuan_beli, nama_kemasan, \
         susut_persen, DATE_FORMAT(diperbarui_pada, ",
        tgl!(),
        ") AS diperbarui_pada \
         FROM bahan WHERE usaha_id = ? ORDER BY id"
    ))
    .bind(usaha_id)
    .fetch_all(&mut *conn)
    .await?;
    let riwayat: Vec<CadanganRiwayat> = sqlx::query_as(concat!(
        "SELECT h.bahan_id, h.harga_beli, h.jumlah_beli, h.satuan_beli, \
         DATE_FORMAT(h.tanggal, ",
        tgl!(),
        ") AS tanggal \
         FROM riwayat_harga h JOIN bahan b ON b.id = h.bahan_id \
         WHERE b.usaha_id = ? ORDER BY h.tanggal, h.id"
    ))
    .bind(usaha_id)
    .fetch_all(&mut *conn)
    .await?;
    let posisi: HashMap<i64, usize> = bahan.iter().enumerate().map(|(i, b)| (b.id, i)).collect();
    for r in riwayat {
        if let Some(&i) = posisi.get(&r.bahan_id) {
            bahan[i].riwayat.push(r);
        }
    }

    let mut resep: Vec<CadanganResep> = sqlx::query_as(concat!(
        "SELECT id, nama, kategori, hasil_jumlah, hasil_satuan, harga_jual, catatan, \
         DATE_FORMAT(diperbarui_pada, ",
        tgl!(),
        ") AS diperbarui_pada \
         FROM resep WHERE usaha_id = ? ORDER BY id"
    ))
    .bind(usaha_id)
    .fetch_all(&mut *conn)
    .await?;
    let item: Vec<CadanganItem> = sqlx::query_as(
        "SELECT i.resep_id, i.bahan_id, i.sub_resep_id, i.jumlah, i.satuan \
         FROM item_resep i JOIN resep r ON r.id = i.resep_id \
         WHERE r.usaha_id = ? ORDER BY i.resep_id, i.urutan, i.id",
    )
    .bind(usaha_id)
    .fetch_all(&mut *conn)
    .await?;
    let biaya: Vec<CadanganBiaya> = sqlx::query_as(
        "SELECT b.resep_id, b.nama, b.nominal, CAST(b.basis AS CHAR) AS basis \
         FROM biaya_lain b JOIN resep r ON r.id = b.resep_id \
         WHERE r.usaha_id = ? ORDER BY b.resep_id, b.urutan, b.id",
    )
    .bind(usaha_id)
    .fetch_all(&mut *conn)
    .await?;
    let posisi: HashMap<i64, usize> = resep.iter().enumerate().map(|(i, r)| (r.id, i)).collect();
    for i in item {
        if let Some(&p) = posisi.get(&i.resep_id) {
            resep[p].item.push(i);
        }
    }
    for b in biaya {
        if let Some(&p) = posisi.get(&b.resep_id) {
            resep[p].biaya_lain.push(b);
        }
    }

    let dibuat_pada: String =
        sqlx::query_scalar(concat!("SELECT DATE_FORMAT(UTC_TIMESTAMP(), ", tgl!(), ")"))
            .fetch_one(&mut *conn)
            .await?;

    Ok(Cadangan {
        format: FORMAT.into(),
        versi: VERSI,
        dibuat_pada,
        pengaturan,
        channel,
        bahan,
        resep,
    })
}

/// Isi cadangan yang sudah lolos validasi, siap ditulis.
struct Rapi {
    nama_usaha: String,
    pembulatan: Pembulatan,
    bahan: Vec<(i64, bahan::InputBahan)>,
    resep: Vec<(i64, resep::InputResep)>,
    channel: Vec<(String, Decimal, bool)>,
}

fn salah(pesan: impl Into<String>) -> TakarError {
    TakarError::validasi(pesan)
}

/// Tambahkan nama bahan/resep ke pesan error supaya mudah dicari di berkas.
fn konteks<T>(hasil: Hasil<T>, jenis: &str, nama: &str) -> Hasil<T> {
    hasil.map_err(|e| TakarError::new(e.kode, format!("{jenis} {nama}: {}", e.pesan)))
}

/// Validasi seluruh isi cadangan tanpa menyentuh database.
/// Batas isi berkas cadangan. Jauh di atas pemakaian wajar satu usaha, tapi mencegah
/// berkas 20 MB berisi ratusan ribu baris membebani database dalam satu transaksi.
pub const MAKS_BAHAN: usize = 3000;
pub const MAKS_RESEP: usize = 2000;
pub const MAKS_CHANNEL: usize = 50;
pub const MAKS_RIWAYAT_PER_BAHAN: usize = 1000;
pub const MAKS_ITEM_PER_RESEP: usize = 300;
pub const MAKS_BIAYA_PER_RESEP: usize = 100;

fn cek_ukuran(c: &Cadangan) -> Hasil<()> {
    let lewat = |apa: &str, maks: usize| {
        Err(salah(format!("Cadangan terlalu besar: {apa} lebih dari {maks}")))
    };
    if c.bahan.len() > MAKS_BAHAN {
        return lewat("jumlah bahan", MAKS_BAHAN);
    }
    if c.resep.len() > MAKS_RESEP {
        return lewat("jumlah resep", MAKS_RESEP);
    }
    if c.channel.len() > MAKS_CHANNEL {
        return lewat("jumlah channel", MAKS_CHANNEL);
    }
    if c.bahan.iter().any(|b| b.riwayat.len() > MAKS_RIWAYAT_PER_BAHAN) {
        return lewat("riwayat harga satu bahan", MAKS_RIWAYAT_PER_BAHAN);
    }
    if c.resep.iter().any(|r| r.item.len() > MAKS_ITEM_PER_RESEP) {
        return lewat("isi satu resep", MAKS_ITEM_PER_RESEP);
    }
    if c.resep.iter().any(|r| r.biaya_lain.len() > MAKS_BIAYA_PER_RESEP) {
        return lewat("biaya lain satu resep", MAKS_BIAYA_PER_RESEP);
    }
    Ok(())
}

fn validasi(c: &Cadangan) -> Hasil<Rapi> {
    if c.format != FORMAT {
        return Err(salah("Berkas ini bukan cadangan Takar"));
    }
    cek_ukuran(c)?;
    if c.versi > VERSI {
        return Err(salah(
            "Cadangan ini dibuat oleh versi Takar yang lebih baru. Perbarui aplikasinya dulu",
        ));
    }

    let p = &c.pengaturan;
    let nama_usaha = teks_opsional(Some(&p.nama_usaha), "Nama usaha", 100)?.unwrap_or_default();
    validasi_margin(p.target_margin_persen)?;
    let pembulatan = Pembulatan::dari_angka(i64::from(p.pembulatan))?;
    if p.biaya_tetap_bulanan < 0 {
        return Err(salah("Biaya tetap bulanan tidak boleh minus"));
    }
    crate::db::cek_rupiah(p.biaya_tetap_bulanan, "Biaya tetap bulanan")?;

    let mut nama_channel = HashSet::new();
    let mut channel_rapi = Vec::with_capacity(c.channel.len());
    for ch in &c.channel {
        let nama = channel::rapikan(&ch.nama, ch.komisi_persen)?;
        if !nama_channel.insert(nama.to_lowercase()) {
            return Err(salah(format!("Channel {nama} muncul dua kali")));
        }
        channel_rapi.push((nama, ch.komisi_persen, ch.bawaan));
    }

    let mut katalog = Katalog::new();
    let mut bahan_rapi = Vec::with_capacity(c.bahan.len());
    let mut id_bahan = HashSet::new();
    for b in &c.bahan {
        if !id_bahan.insert(b.id) {
            return Err(salah(format!("Id bahan {} muncul dua kali", b.id)));
        }
        let satuan: Satuan = konteks(b.satuan_beli.parse(), "Bahan", &b.nama)?;
        let input = konteks(
            bahan::rapikan(&bahan::InputBahan {
                nama: b.nama.clone(),
                kategori: b.kategori.clone(),
                harga_beli: b.harga_beli,
                jumlah_beli: b.jumlah_beli,
                satuan_beli: satuan,
                nama_kemasan: b.nama_kemasan.clone(),
                susut_persen: b.susut_persen,
            }),
            "Bahan",
            &b.nama,
        )?;
        for r in &b.riwayat {
            if r.harga_beli <= 0 || r.jumlah_beli <= Decimal::ZERO {
                return Err(salah(format!("Riwayat harga {} tidak valid", b.nama)));
            }
            konteks(r.satuan_beli.parse::<Satuan>(), "Riwayat harga", &b.nama)?;
        }
        katalog.tambah_bahan(crate::domain::model::Bahan {
            id: b.id,
            nama: input.nama.clone(),
            harga_beli: Decimal::from(input.harga_beli),
            jumlah_beli: input.jumlah_beli,
            satuan_beli: input.satuan_beli,
            susut_persen: input.susut_persen,
        });
        bahan_rapi.push((b.id, input));
    }

    let id_resep: HashSet<i64> = c.resep.iter().map(|r| r.id).collect();
    if id_resep.len() != c.resep.len() {
        return Err(salah("Ada id resep yang muncul dua kali"));
    }
    let mut resep_rapi = Vec::with_capacity(c.resep.len());
    for r in &c.resep {
        let mut item = Vec::with_capacity(r.item.len());
        for i in &r.item {
            let komponen = match (i.bahan_id, i.sub_resep_id) {
                (Some(b), None) if id_bahan.contains(&b) => Komponen::Bahan(b),
                (None, Some(s)) if id_resep.contains(&s) => Komponen::SubResep(s),
                _ => {
                    return Err(salah(format!(
                        "Resep {}: ada isi resep yang bahannya tidak ditemukan",
                        r.nama
                    )));
                }
            };
            item.push(resep::InputItem {
                komponen,
                jumlah: i.jumlah,
                satuan: konteks(i.satuan.parse(), "Resep", &r.nama)?,
            });
        }
        let input = konteks(
            resep::rapikan(&resep::InputResep {
                nama: r.nama.clone(),
                kategori: r.kategori.clone(),
                hasil_jumlah: r.hasil_jumlah,
                hasil_satuan: r.hasil_satuan.clone(),
                harga_jual: r.harga_jual,
                catatan: r.catatan.clone(),
                item,
                biaya_lain: r
                    .biaya_lain
                    .iter()
                    .map(|b| {
                        Ok(resep::InputBiaya {
                            nama: b.nama.clone(),
                            nominal: b.nominal,
                            basis: konteks(b.basis.parse::<BasisBiaya>(), "Resep", &r.nama)?,
                        })
                    })
                    .collect::<Hasil<_>>()?,
            }),
            "Resep",
            &r.nama,
        )?;
        katalog.tambah_resep(input.ke_domain(r.id));
        resep_rapi.push((r.id, input));
    }
    // Semua resep harus bisa dihitung: tidak ada siklus, satuan cocok.
    for (id, input) in &resep_rapi {
        konteks(katalog.cek_siklus(*id), "Resep", &input.nama)?;
        konteks(katalog.hitung_hpp(*id).map(|_| ()), "Resep", &input.nama)?;
    }

    Ok(Rapi {
        nama_usaha,
        pembulatan,
        bahan: bahan_rapi,
        resep: resep_rapi,
        channel: channel_rapi,
    })
}

/// Ganti seluruh data usaha dengan isi cadangan.
pub async fn pulihkan(pool: &MySqlPool, usaha_id: i64, c: &Cadangan) -> Hasil<Ringkasan> {
    let rapi = validasi(c)?;
    let mut tx = pool.begin().await?;
    let conn: &mut MySqlConnection = &mut tx;

    let ada: Option<i64> = sqlx::query_scalar("SELECT id FROM usaha WHERE id = ? FOR UPDATE")
        .bind(usaha_id)
        .fetch_optional(&mut *conn)
        .await?;
    if ada.is_none() {
        return Err(TakarError::tidak_ditemukan("Usaha tidak ditemukan"));
    }
    let pro = crate::db::usaha::pro_aktif(&mut *conn, usaha_id, false).await?;
    crate::domain::paket::cek_pulihkan(pro, rapi.resep.len())?;

    // Hapus data lama. Item resep dulu karena FK ke bahan/sub-resep tidak CASCADE.
    for sql in [
        "DELETE i FROM item_resep i JOIN resep r ON r.id = i.resep_id WHERE r.usaha_id = ?",
        "DELETE FROM resep WHERE usaha_id = ?",
        "DELETE FROM bahan WHERE usaha_id = ?",
        "DELETE FROM channel_jual WHERE usaha_id = ?",
    ] {
        sqlx::query(sql).bind(usaha_id).execute(&mut *conn).await?;
    }

    let p = &c.pengaturan;
    sqlx::query(
        "UPDATE usaha SET nama_usaha = ?, target_margin_persen = ?, pembulatan = ?, \
         biaya_tetap_bulanan = ?, onboarding_selesai = ? WHERE id = ?",
    )
    .bind(&rapi.nama_usaha)
    .bind(p.target_margin_persen)
    .bind(rapi.pembulatan.angka() as i32)
    .bind(p.biaya_tetap_bulanan)
    .bind(p.onboarding_selesai)
    .bind(usaha_id)
    .execute(&mut *conn)
    .await?;

    let mut ada_bawaan = false;
    for (urutan, (nama, komisi, bawaan)) in rapi.channel.iter().enumerate() {
        // Hanya satu channel bawaan.
        let bawaan = *bawaan && !ada_bawaan;
        ada_bawaan |= bawaan;
        sqlx::query(
            "INSERT INTO channel_jual (usaha_id, nama, komisi_persen, urutan, bawaan) \
             VALUES (?, ?, ?, ?, ?)",
        )
        .bind(usaha_id)
        .bind(nama)
        .bind(komisi)
        .bind(urutan as i32)
        .bind(bawaan)
        .execute(&mut *conn)
        .await
        .map_err(|e| petakan_nama_kembar(e, format!("Channel {nama} muncul dua kali")))?;
    }

    let mut peta_bahan = HashMap::with_capacity(rapi.bahan.len());
    for ((id_lama, b), asli) in rapi.bahan.iter().zip(&c.bahan) {
        let id = sqlx::query(concat!(
            "INSERT INTO bahan (usaha_id, nama, kategori, harga_beli, jumlah_beli, satuan_beli, \
             nama_kemasan, susut_persen, diperbarui_pada) VALUES (?, ?, ?, ?, ?, ?, ?, ?, \
             COALESCE(STR_TO_DATE(?, ",
            tgl!(),
            "), UTC_TIMESTAMP()))"
        ))
        .bind(usaha_id)
        .bind(&b.nama)
        .bind(&b.kategori)
        .bind(b.harga_beli)
        .bind(b.jumlah_beli)
        .bind(b.satuan_beli.kode())
        .bind(&b.nama_kemasan)
        .bind(b.susut_persen)
        .bind(&asli.diperbarui_pada)
        .execute(&mut *conn)
        .await
        .map_err(|e| petakan_nama_kembar(e, format!("Bahan {} muncul dua kali", b.nama)))?
        .last_insert_id() as i64;
        peta_bahan.insert(*id_lama, id);

        let riwayat: Vec<(i64, Decimal, &str, &str)> = if asli.riwayat.is_empty() {
            vec![(b.harga_beli, b.jumlah_beli, b.satuan_beli.kode(), "")]
        } else {
            asli.riwayat
                .iter()
                .map(|r| {
                    (
                        r.harga_beli,
                        r.jumlah_beli,
                        r.satuan_beli.as_str(),
                        r.tanggal.as_str(),
                    )
                })
                .collect()
        };
        for (harga, jumlah, satuan, tanggal) in riwayat {
            sqlx::query(concat!("INSERT INTO riwayat_harga (bahan_id, harga_beli, jumlah_beli, satuan_beli, tanggal) \
                 VALUES (?, ?, ?, ?, COALESCE(STR_TO_DATE(?, ", tgl!(), "), UTC_TIMESTAMP()))"))
            .bind(id)
            .bind(harga)
            .bind(jumlah)
            .bind(satuan)
            .bind(tanggal)
            .execute(&mut *conn)
            .await?;
        }
    }

    // Semua resep dulu, baru isinya: sub-resep boleh menunjuk resep mana pun di berkas.
    let mut peta_resep = HashMap::with_capacity(rapi.resep.len());
    for ((id_lama, r), asli) in rapi.resep.iter().zip(&c.resep) {
        let id = sqlx::query(concat!(
            "INSERT INTO resep (usaha_id, nama, kategori, hasil_jumlah, hasil_satuan, harga_jual, \
             catatan, diperbarui_pada) VALUES (?, ?, ?, ?, ?, ?, ?, \
             COALESCE(STR_TO_DATE(?, ",
            tgl!(),
            "), UTC_TIMESTAMP()))"
        ))
        .bind(usaha_id)
        .bind(&r.nama)
        .bind(&r.kategori)
        .bind(r.hasil_jumlah)
        .bind(&r.hasil_satuan)
        .bind(r.harga_jual)
        .bind(&r.catatan)
        .bind(&asli.diperbarui_pada)
        .execute(&mut *conn)
        .await
        .map_err(|e| petakan_nama_kembar(e, format!("Resep {} muncul dua kali", r.nama)))?
        .last_insert_id() as i64;
        peta_resep.insert(*id_lama, id);
    }
    for (id_lama, r) in &rapi.resep {
        let resep_id = peta_resep[id_lama];
        for (urutan, item) in r.item.iter().enumerate() {
            let (bahan_id, sub_resep_id) = match item.komponen {
                Komponen::Bahan(b) => (Some(peta_bahan[&b]), None),
                Komponen::SubResep(s) => (None, Some(peta_resep[&s])),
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
            .execute(&mut *conn)
            .await?;
        }
        for (urutan, b) in r.biaya_lain.iter().enumerate() {
            sqlx::query(
                "INSERT INTO biaya_lain (resep_id, urutan, nama, nominal, basis) \
                 VALUES (?, ?, ?, ?, ?)",
            )
            .bind(resep_id)
            .bind(urutan as i32)
            .bind(&b.nama)
            .bind(b.nominal)
            .bind(b.basis.kode())
            .execute(&mut *conn)
            .await?;
        }
    }

    tx.commit().await?;
    Ok(Ringkasan {
        bahan: rapi.bahan.len(),
        resep: rapi.resep.len(),
        channel: rapi.channel.len(),
    })
}
