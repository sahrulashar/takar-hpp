//! GET /api/resep/{id}/pdf: kartu resep (rincian HPP & harga jual) sebagai PDF. Khusus Pro.

use axum::extract::State;
use axum::http::header;
use axum::response::{IntoResponse, Response};
use rust_decimal::{Decimal, RoundingStrategy};

use crate::api::{IdPath, Sesi, StateApp};
use crate::db::{channel, katalog, resep, usaha};
use crate::domain::harga::{analisis_harga, harga_saran};
use crate::domain::hpp::JenisKomponen;
use crate::domain::paket;
use crate::error::{Hasil, TakarError};
use crate::pdf::{muat, Pdf, Rata, MARGIN};

const HITAM: [f32; 3] = [0.11, 0.11, 0.11];
const ABU: [f32; 3] = [0.42, 0.42, 0.42];
const GARIS: [f32; 3] = [0.85, 0.83, 0.80];
const AKSEN: [f32; 3] = [0.75, 0.33, 0.13];
const LATAR: [f32; 3] = [0.98, 0.95, 0.91];

/// 12500 → "Rp 12.500" (dibulatkan ke rupiah terdekat).
pub fn rupiah(nilai: Decimal) -> String {
    let n = nilai
        .round_dp_with_strategy(0, RoundingStrategy::MidpointAwayFromZero)
        .mantissa();
    let tanda = if n < 0 { "-" } else { "" };
    let digit = n.unsigned_abs().to_string();
    let mut s = String::new();
    for (i, c) in digit.chars().enumerate() {
        if i > 0 && (digit.len() - i).is_multiple_of(3) {
            s.push('.');
        }
        s.push(c);
    }
    format!("{tanda}Rp {s}")
}

/// 37.125 → "37,1%"
pub fn persen(nilai: Decimal) -> String {
    let r = nilai.round_dp_with_strategy(1, RoundingStrategy::MidpointAwayFromZero);
    format!("{}%", format!("{r:.1}").replace('.', ","))
}

fn jumlah(nilai: Decimal) -> String {
    nilai.normalize().to_string().replace('.', ",")
}

/// Nama berkas aman: huruf/angka/strip saja.
pub fn nama_berkas(nama: &str) -> String {
    let mut s: String = nama
        .chars()
        .map(|c| if c.is_ascii_alphanumeric() { c.to_ascii_lowercase() } else { '-' })
        .collect();
    while s.contains("--") {
        s = s.replace("--", "-");
    }
    let s = s.trim_matches('-');
    let s: String = s.chars().take(60).collect();
    if s.is_empty() {
        "resep".into()
    } else {
        s
    }
}

pub async fn kartu(
    State(app): State<StateApp>,
    sesi: Sesi,
    IdPath(id): IdPath<i64>,
) -> Result<Response, TakarError> {
    let pro = usaha::pro_aktif(&mut *app.pool.acquire().await?, sesi.usaha_id, false).await?;
    paket::cek_ekspor_pdf(pro)?;
    sesi.cek_kerja_berat(&app)?;
    let berkas = susun(&app, &sesi, id).await?;
    let (isi, nama) = berkas;
    Ok((
        [
            (header::CONTENT_TYPE, "application/pdf".to_string()),
            (
                header::CONTENT_DISPOSITION,
                format!("attachment; filename=\"takar-{nama}.pdf\""),
            ),
        ],
        isi,
    )
        .into_response())
}

async fn susun(app: &StateApp, sesi: &Sesi, id: i64) -> Hasil<(Vec<u8>, String)> {
    let data = resep::ambil(&app.pool, sesi.usaha_id, id).await?;
    let pengaturan = usaha::ambil_pengaturan(&app.pool, sesi.usaha_id).await?;
    let semua_channel = channel::daftar(&app.pool, sesi.usaha_id).await?;
    let rincian = katalog::muat(&app.pool, sesi.usaha_id)
        .await?
        .hitung_hpp(id)?;
    let info = &data.info;

    let nama_usaha = if pengaturan.nama_usaha.trim().is_empty() {
        "Takar".to_string()
    } else {
        pengaturan.nama_usaha.clone()
    };
    let mut p = Pdf::new(format!("{nama_usaha}  |  dibuat dengan Takar"));
    let kanan = Pdf::kanan();
    let lebar = Pdf::lebar_isi();

    // Kepala
    let y = p.y;
    p.teks(MARGIN, y, 9.0, true, AKSEN, Rata::Kiri, &muat(&nama_usaha.to_uppercase(), lebar, 9.0, true));
    p.y -= 26.0;
    let y = p.y;
    p.teks(MARGIN, y, 22.0, true, HITAM, Rata::Kiri, &muat(&info.nama, lebar, 22.0, true));
    p.y -= 18.0;
    let y = p.y;
    let sub = format!(
        "{}  •  hasil {} {}",
        info.kategori,
        jumlah(info.hasil_jumlah),
        info.hasil_satuan
    );
    p.teks(MARGIN, y, 10.0, false, ABU, Rata::Kiri, &muat(&sub, lebar, 10.0, false));
    p.y -= 22.0;

    // Kotak ringkasan HPP
    let tinggi_kotak = 58.0;
    p.kotak(MARGIN, p.y - tinggi_kotak, lebar, tinggi_kotak, LATAR);
    let atas = p.y - 18.0;
    let kolom = lebar / 3.0;
    let ringkas = [
        ("HPP per porsi", rupiah(rincian.hpp_per_porsi)),
        ("HPP per batch", rupiah(rincian.hpp_batch)),
        (
            "Harga jual",
            info.harga_jual
                .map(|h| rupiah(Decimal::from(h)))
                .unwrap_or_else(|| "belum diisi".into()),
        ),
    ];
    for (i, (label, nilai)) in ringkas.iter().enumerate() {
        let x = MARGIN + 14.0 + kolom * i as f32;
        p.teks(x, atas, 8.5, false, ABU, Rata::Kiri, label);
        p.teks(x, atas - 22.0, 15.0, true, HITAM, Rata::Kiri, nilai);
    }
    p.y -= tinggi_kotak + 26.0;

    // Rincian biaya
    let x_batch = kanan - 150.0;
    let x_porsi = kanan - 60.0;
    let x_persen = kanan;
    let judul_tabel = |p: &mut Pdf, judul: &str| {
        p.pastikan_ruang(40.0);
        let y = p.y;
        p.teks(MARGIN, y, 11.0, true, HITAM, Rata::Kiri, judul);
        p.y -= 16.0;
        let y = p.y;
        p.teks(MARGIN, y, 8.0, true, ABU, Rata::Kiri, "KOMPONEN");
        p.teks(x_batch, y, 8.0, true, ABU, Rata::Kanan, "BIAYA");
        p.teks(x_porsi, y, 8.0, true, ABU, Rata::Kanan, "PER PORSI");
        p.teks(x_persen, y, 8.0, true, ABU, Rata::Kanan, "% HPP");
        p.y -= 6.0;
        let y = p.y;
        p.garis(MARGIN, y, kanan, 0.6, GARIS);
        p.y -= 14.0;
    };
    judul_tabel(&mut p, "Rincian biaya");
    for k in &rincian.komponen {
        p.pastikan_ruang(16.0);
        let y = p.y;
        let label = match k.jenis {
            JenisKomponen::Bahan => k.nama.clone(),
            JenisKomponen::SubResep => format!("{} (sub-resep)", k.nama),
            JenisKomponen::BiayaPerBatch => format!("{} (per batch)", k.nama),
            JenisKomponen::BiayaPerPorsi => format!("{} (per porsi)", k.nama),
        };
        p.teks(MARGIN, y, 9.5, false, HITAM, Rata::Kiri, &muat(&label, x_batch - MARGIN - 70.0, 9.5, false));
        p.teks(x_batch, y, 9.5, false, HITAM, Rata::Kanan, &rupiah(k.biaya));
        p.teks(x_porsi, y, 9.5, false, HITAM, Rata::Kanan, &rupiah(k.per_porsi));
        p.teks(x_persen, y, 9.5, false, ABU, Rata::Kanan, &persen(k.persen_hpp));
        p.y -= 6.0;
        let y = p.y;
        p.garis(MARGIN, y, kanan, 0.3, GARIS);
        p.y -= 12.0;
    }
    p.pastikan_ruang(18.0);
    let y = p.y;
    p.teks(MARGIN, y, 10.0, true, HITAM, Rata::Kiri, "Total HPP");
    p.teks(x_batch, y, 10.0, true, HITAM, Rata::Kanan, &rupiah(rincian.hpp_batch));
    p.teks(x_porsi, y, 10.0, true, HITAM, Rata::Kanan, &rupiah(rincian.hpp_per_porsi));
    p.y -= 30.0;

    // Margin harga jual sekarang
    if let Some(h) = info.harga_jual {
        if let Ok(a) = analisis_harga(Decimal::from(h), rincian.hpp_per_porsi, Decimal::ZERO) {
            p.pastikan_ruang(40.0);
            let y = p.y;
            p.teks(MARGIN, y, 11.0, true, HITAM, Rata::Kiri, "Harga jual sekarang");
            p.y -= 16.0;
            let y = p.y;
            let baris = format!(
                "Untung {} per porsi  •  margin {}  •  food cost {}",
                rupiah(a.untung_per_porsi),
                persen(a.margin_aktual_persen),
                persen(a.food_cost_persen)
            );
            p.teks(MARGIN, y, 9.5, false, HITAM, Rata::Kiri, &muat(&baris, lebar, 9.5, false));
            p.y -= 28.0;
        }
    }

    // Harga saran per channel
    p.pastikan_ruang(40.0);
    let y = p.y;
    let judul = format!(
        "Harga saran per channel (target margin {})",
        persen(pengaturan.target_margin_persen)
    );
    p.teks(MARGIN, y, 11.0, true, HITAM, Rata::Kiri, &judul);
    p.y -= 16.0;
    let y = p.y;
    p.teks(MARGIN, y, 8.0, true, ABU, Rata::Kiri, "CHANNEL");
    p.teks(x_batch, y, 8.0, true, ABU, Rata::Kanan, "KOMISI");
    p.teks(x_persen, y, 8.0, true, ABU, Rata::Kanan, "HARGA SARAN");
    p.y -= 6.0;
    let y = p.y;
    p.garis(MARGIN, y, kanan, 0.6, GARIS);
    p.y -= 14.0;
    for c in &semua_channel {
        p.pastikan_ruang(16.0);
        let y = p.y;
        let saran = harga_saran(
            rincian.hpp_per_porsi,
            pengaturan.target_margin_persen,
            c.komisi_persen,
            pengaturan.pembulatan,
        )
        .map(rupiah)
        .unwrap_or_else(|_| "tidak mungkin".into());
        p.teks(MARGIN, y, 9.5, false, HITAM, Rata::Kiri, &muat(&c.nama, x_batch - MARGIN - 70.0, 9.5, false));
        p.teks(x_batch, y, 9.5, false, ABU, Rata::Kanan, &persen(c.komisi_persen));
        p.teks(x_persen, y, 9.5, true, HITAM, Rata::Kanan, &saran);
        p.y -= 6.0;
        let y = p.y;
        p.garis(MARGIN, y, kanan, 0.3, GARIS);
        p.y -= 12.0;
    }

    if let Some(catatan) = info.catatan.as_deref().filter(|c| !c.trim().is_empty()) {
        p.y -= 10.0;
        p.pastikan_ruang(30.0);
        let y = p.y;
        p.teks(MARGIN, y, 11.0, true, HITAM, Rata::Kiri, "Catatan");
        p.y -= 15.0;
        for baris in bungkus(catatan, 95).into_iter().take(40) {
            p.pastikan_ruang(14.0);
            let y = p.y;
            p.teks(MARGIN, y, 9.5, false, HITAM, Rata::Kiri, &baris);
            p.y -= 13.0;
        }
    }

    Ok((p.selesai(), nama_berkas(&info.nama)))
}

/// Pecah teks per kata supaya tiap baris maksimal `maks` karakter.
fn bungkus(teks: &str, maks: usize) -> Vec<String> {
    let mut hasil = Vec::new();
    for paragraf in teks.lines() {
        let mut baris = String::new();
        for kata in paragraf.split_whitespace() {
            let kata: String = kata.chars().take(maks).collect();
            if !baris.is_empty() && baris.chars().count() + 1 + kata.chars().count() > maks {
                hasil.push(std::mem::take(&mut baris));
            }
            if !baris.is_empty() {
                baris.push(' ');
            }
            baris.push_str(&kata);
        }
        hasil.push(baris);
    }
    hasil
}

#[cfg(test)]
mod tests {
    use super::*;
    use rust_decimal_macros::dec;

    #[test]
    fn format_rupiah_dan_persen() {
        assert_eq!(rupiah(dec!(12500)), "Rp 12.500");
        assert_eq!(rupiah(dec!(999.5)), "Rp 1.000");
        assert_eq!(rupiah(dec!(1234567)), "Rp 1.234.567");
        assert_eq!(rupiah(dec!(0)), "Rp 0");
        assert_eq!(rupiah(dec!(-2500)), "-Rp 2.500");
        assert_eq!(persen(dec!(37.125)), "37,1%");
        assert_eq!(persen(dec!(40)), "40,0%");
        assert_eq!(jumlah(dec!(1.50)), "1,5");
    }

    #[test]
    fn nama_berkas_aman() {
        assert_eq!(nama_berkas("Nastar Keju (500g)"), "nastar-keju-500g");
        assert_eq!(nama_berkas("../../etc/passwd"), "etc-passwd");
        assert_eq!(nama_berkas("\"; rm -rf"), "rm-rf");
        assert_eq!(nama_berkas("日本"), "resep");
    }

    #[test]
    fn bungkus_teks() {
        let b = bungkus("satu dua tiga empat", 9);
        assert_eq!(b, vec!["satu dua", "tiga", "empat"]);
    }
}
