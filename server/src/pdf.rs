//! Penulis PDF sederhana (A4, Helvetica, WinAnsi) untuk kartu resep.
//!
//! Sengaja kecil & tanpa dependensi: hanya teks, garis, dan kotak berwarna.
//! Semua teks di-escape; karakter di luar WinAnsi diganti `?`, jadi input pengguna
//! tidak bisa menyisipkan perintah PDF.

const LEBAR: f32 = 595.0;
const TINGGI: f32 = 842.0;
pub const MARGIN: f32 = 48.0;
const BAWAH: f32 = 64.0;

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Rata {
    Kiri,
    Kanan,
}

pub struct Pdf {
    halaman: Vec<String>,
    isi: String,
    /// Posisi baris berikutnya (dari bawah halaman, satuan pt).
    pub y: f32,
    kaki: String,
}

/// Ubah satu karakter ke byte WinAnsi (`None` = tidak ada padanannya).
fn ke_winansi(c: char) -> Option<u8> {
    let k = c as u32;
    match k {
        0x20..=0x7E => Some(k as u8),
        0xA0..=0xFF => Some(k as u8),
        _ => match c {
            '€' => Some(0x80),
            '‚' => Some(0x82),
            '„' => Some(0x84),
            '…' => Some(0x85),
            '•' => Some(0x95),
            '–' => Some(0x96),
            '—' => Some(0x97),
            '‘' => Some(0x91),
            '’' => Some(0x92),
            '“' => Some(0x93),
            '”' => Some(0x94),
            '™' => Some(0x99),
            _ => None,
        },
    }
}

/// Teks → literal string PDF `( ... )` yang aman.
fn literal(teks: &str) -> String {
    let mut s = String::with_capacity(teks.len() + 2);
    s.push('(');
    for c in teks.chars() {
        let c = if c == '→' { '>' } else { c };
        let b = if c.is_control() {
            b' '
        } else {
            ke_winansi(c).unwrap_or(b'?')
        };
        match b {
            b'(' | b')' | b'\\' => {
                s.push('\\');
                s.push(b as char);
            }
            0x20..=0x7E => s.push(b as char),
            _ => s.push_str(&format!("\\{b:03o}")),
        }
    }
    s.push(')');
    s
}

/// Perkiraan lebar teks Helvetica (pt), cukup untuk rata kanan angka.
pub fn lebar_teks(teks: &str, ukuran: f32, tebal: bool) -> f32 {
    let satuan: u32 = teks
        .chars()
        .map(|c| match c {
            '0'..='9' => 556,
            '.' | ',' | ' ' | ':' | 'i' | 'l' | 'j' | '!' | '|' => 278,
            'f' | 't' | 'I' | '/' | '(' | ')' | '-' => 333,
            'r' => 333,
            '%' => 889,
            'm' | 'M' | 'W' => 833,
            'w' => 722,
            'A'..='Z' => 667,
            _ => 556,
        })
        .sum();
    let faktor = if tebal { 1.05 } else { 1.0 };
    satuan as f32 * ukuran / 1000.0 * faktor
}

/// Potong teks supaya muat di lebar tertentu (tambah "...").
pub fn muat(teks: &str, lebar: f32, ukuran: f32, tebal: bool) -> String {
    if lebar_teks(teks, ukuran, tebal) <= lebar {
        return teks.to_string();
    }
    let mut s: String = teks.to_string();
    while !s.is_empty() && lebar_teks(&format!("{s}..."), ukuran, tebal) > lebar {
        s.pop();
    }
    format!("{}...", s.trim_end())
}

fn angka(n: f32) -> String {
    let s = format!("{n:.2}");
    s.trim_end_matches('0').trim_end_matches('.').to_string()
}

impl Pdf {
    pub fn new(kaki: impl Into<String>) -> Self {
        Self {
            halaman: Vec::new(),
            isi: String::new(),
            y: TINGGI - MARGIN,
            kaki: kaki.into(),
        }
    }

    pub fn lebar_isi() -> f32 {
        LEBAR - 2.0 * MARGIN
    }

    pub fn kanan() -> f32 {
        LEBAR - MARGIN
    }

    /// Pindah halaman jika sisa ruang kurang dari `tinggi`.
    pub fn pastikan_ruang(&mut self, tinggi: f32) {
        if self.y - tinggi < BAWAH {
            self.tutup_halaman();
            self.y = TINGGI - MARGIN;
        }
    }

    fn tutup_halaman(&mut self) {
        let mut isi = std::mem::take(&mut self.isi);
        let nomor = self.halaman.len() + 1;
        let kaki = format!("{}  |  hal. {nomor}", self.kaki);
        isi.push_str(&format!(
            "0.55 0.55 0.55 rg BT /F1 8 Tf {} 36 Td {} Tj ET\n",
            angka(MARGIN),
            literal(&kaki)
        ));
        self.halaman.push(isi);
    }

    /// Tulis teks dengan garis dasar di `y`. `x` = tepi kiri (Kiri) atau kanan (Kanan).
    #[allow(clippy::too_many_arguments)]
    pub fn teks(&mut self, x: f32, y: f32, ukuran: f32, tebal: bool, warna: [f32; 3], rata: Rata, teks: &str) {
        let x = match rata {
            Rata::Kiri => x,
            Rata::Kanan => x - lebar_teks(teks, ukuran, tebal),
        };
        self.isi.push_str(&format!(
            "{} {} {} rg BT /{} {} Tf {} {} Td {} Tj ET\n",
            angka(warna[0]),
            angka(warna[1]),
            angka(warna[2]),
            if tebal { "F2" } else { "F1" },
            angka(ukuran),
            angka(x),
            angka(y),
            literal(teks)
        ));
    }

    pub fn garis(&mut self, x1: f32, y: f32, x2: f32, tebal: f32, warna: [f32; 3]) {
        self.isi.push_str(&format!(
            "{} {} {} RG {} w {} {} m {} {} l S\n",
            angka(warna[0]),
            angka(warna[1]),
            angka(warna[2]),
            angka(tebal),
            angka(x1),
            angka(y),
            angka(x2),
            angka(y)
        ));
    }

    pub fn kotak(&mut self, x: f32, y: f32, l: f32, t: f32, warna: [f32; 3]) {
        self.isi.push_str(&format!(
            "{} {} {} rg {} {} {} {} re f\n",
            angka(warna[0]),
            angka(warna[1]),
            angka(warna[2]),
            angka(x),
            angka(y),
            angka(l),
            angka(t)
        ));
    }

    /// Susun berkas PDF lengkap.
    pub fn selesai(mut self) -> Vec<u8> {
        if !self.isi.is_empty() || self.halaman.is_empty() {
            self.tutup_halaman();
        }
        let n = self.halaman.len();
        // Objek: 1 katalog, 2 daftar halaman, 3 font biasa, 4 font tebal,
        // lalu per halaman: halaman (5+2i) & isinya (6+2i).
        let mut obj: Vec<Vec<u8>> = Vec::with_capacity(4 + 2 * n);
        obj.push(b"<< /Type /Catalog /Pages 2 0 R >>".to_vec());
        let anak: Vec<String> = (0..n).map(|i| format!("{} 0 R", 5 + 2 * i)).collect();
        obj.push(format!("<< /Type /Pages /Kids [{}] /Count {n} >>", anak.join(" ")).into_bytes());
        for nama in ["Helvetica", "Helvetica-Bold"] {
            obj.push(
                format!("<< /Type /Font /Subtype /Type1 /BaseFont /{nama} /Encoding /WinAnsiEncoding >>")
                    .into_bytes(),
            );
        }
        for (i, isi) in self.halaman.iter().enumerate() {
            obj.push(
                format!(
                    "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {} {}] \
                     /Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents {} 0 R >>",
                    angka(LEBAR),
                    angka(TINGGI),
                    6 + 2 * i
                )
                .into_bytes(),
            );
            let mut aliran = format!("<< /Length {} >>\nstream\n", isi.len()).into_bytes();
            aliran.extend_from_slice(isi.as_bytes());
            aliran.extend_from_slice(b"\nendstream");
            obj.push(aliran);
        }

        let mut out: Vec<u8> = b"%PDF-1.4\n%\xE2\xE3\xCF\xD3\n".to_vec();
        let mut posisi = Vec::with_capacity(obj.len());
        for (i, o) in obj.iter().enumerate() {
            posisi.push(out.len());
            out.extend_from_slice(format!("{} 0 obj\n", i + 1).as_bytes());
            out.extend_from_slice(o);
            out.extend_from_slice(b"\nendobj\n");
        }
        let xref = out.len();
        out.extend_from_slice(format!("xref\n0 {}\n0000000000 65535 f \n", obj.len() + 1).as_bytes());
        for p in posisi {
            out.extend_from_slice(format!("{p:010} 00000 n \n").as_bytes());
        }
        out.extend_from_slice(
            format!(
                "trailer\n<< /Size {} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n",
                obj.len() + 1
            )
            .as_bytes(),
        );
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn teks_di_escape_aman() {
        assert_eq!(literal("Kue (enak)"), "(Kue \\(enak\\))");
        assert_eq!(literal("a\\b"), "(a\\\\b)");
        assert_eq!(literal(") Tj /F1 99 Tf ("), "(\\) Tj /F1 99 Tf \\()");
        assert_eq!(literal("é—"), "(\\351\\227)");
        assert_eq!(literal("日本\n"), "(?? )");
        assert_eq!(literal("40% → 37%"), "(40% > 37%)");
    }

    #[test]
    fn potong_teks_panjang() {
        let t = muat(&"Tepung ".repeat(30), 100.0, 10.0, false);
        assert!(t.ends_with("..."));
        assert!(lebar_teks(&t, 10.0, false) <= 100.0);
        assert_eq!(muat("Gula", 100.0, 10.0, false), "Gula");
    }

    #[test]
    fn berkas_pdf_utuh_dan_xref_tepat() {
        let mut p = Pdf::new("Takar");
        for i in 0..120 {
            p.pastikan_ruang(14.0);
            let y = p.y;
            p.teks(MARGIN, y, 10.0, i % 2 == 0, [0.0, 0.0, 0.0], Rata::Kiri, &format!("Baris {i}"));
            p.y -= 14.0;
        }
        let b = p.selesai();
        assert!(b.starts_with(b"%PDF-1.4"));
        assert!(b.ends_with(b"%%EOF\n"));
        let teks = String::from_utf8_lossy(&b);
        assert!(teks.contains("/Count 3"), "120 baris x 14pt = 3 halaman");
        // Setiap offset di xref harus menunjuk tepat ke "N 0 obj".
        let mulai = teks.rfind("\nxref\n").unwrap() + 1;
        let baris: Vec<&str> = teks[mulai..].lines().skip(3).take_while(|l| l.ends_with(" n ")).collect();
        assert_eq!(baris.len(), 4 + 2 * 3);
        for (i, l) in baris.iter().enumerate() {
            let off: usize = l[..10].parse().unwrap();
            assert!(b[off..].starts_with(format!("{} 0 obj", i + 1).as_bytes()));
        }
    }
}
