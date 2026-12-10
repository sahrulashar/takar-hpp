//! Keamanan akun: kata sandi (Argon2id), token login, dan pembatas percobaan.
//!
//! Prinsip:
//! - Kata sandi hanya disimpan sebagai hash Argon2id (garam acak per pengguna).
//! - Token login = 32 byte acak dari OS. Database hanya menyimpan SHA-256-nya, jadi
//!   bocornya database tidak membuat orang bisa masuk ke akun.
//! - Login yang salah memberi pesan yang sama untuk "email tidak ada" dan "sandi salah",
//!   dan tetap menjalankan Argon2 supaya waktunya tidak membocorkan email terdaftar.
//! - Percobaan login dibatasi per email dan per alamat IP.

use std::collections::HashMap;
use std::sync::{Mutex, OnceLock};
use std::time::{Duration, Instant};

use argon2::password_hash::PasswordHasher;
use argon2::password_hash::PasswordVerifier;
use argon2::Argon2;
use base64::Engine;
use sha2::{Digest, Sha256};

use crate::error::{Hasil, KodeError, TakarError};

/// Panjang kata sandi minimal (karakter).
pub const SANDI_MIN: usize = 8;
/// Panjang kata sandi maksimal (byte). Mencegah input raksasa membebani Argon2.
pub const SANDI_MAKS_BYTE: usize = 256;
/// Lama sesi login sebelum harus masuk lagi.
pub const UMUR_SESI_HARI: i64 = 90;

/// Rapikan & validasi email: huruf kecil, tanpa spasi, bentuk `nama@domain.tld`.
pub fn rapikan_email(email: &str) -> Hasil<String> {
    let e = email.trim().to_lowercase();
    let salah = || TakarError::validasi("Alamat email tidak valid");
    if e.is_empty() {
        return Err(TakarError::validasi("Email wajib diisi"));
    }
    if e.len() > 254 || e.chars().any(|c| c.is_whitespace() || c.is_control()) {
        return Err(salah());
    }
    let (lokal, domain) = e.split_once('@').ok_or_else(salah)?;
    if lokal.is_empty()
        || lokal.len() > 64
        || domain.contains('@')
        || !domain.contains('.')
        || domain.starts_with('.')
        || domain.ends_with('.')
        || domain.contains("..")
    {
        return Err(salah());
    }
    Ok(e)
}

/// Aturan kata sandi baru.
pub fn cek_sandi_baru(sandi: &str) -> Hasil<()> {
    if sandi.chars().count() < SANDI_MIN {
        return Err(TakarError::validasi(format!(
            "Kata sandi minimal {SANDI_MIN} karakter"
        )));
    }
    if sandi.len() > SANDI_MAKS_BYTE {
        return Err(TakarError::validasi("Kata sandi terlalu panjang"));
    }
    if sandi.trim().is_empty() {
        return Err(TakarError::validasi("Kata sandi tidak boleh hanya spasi"));
    }
    Ok(())
}

/// Hash kata sandi dengan Argon2id (parameter bawaan: 19 MiB, 2 iterasi).
/// Berat untuk CPU: panggil lewat `spawn_blocking`.
pub fn hash_sandi(sandi: &str) -> Hasil<String> {
    Argon2::default()
        .hash_password(sandi.as_bytes())
        .map(|h| h.to_string())
        .map_err(|e| {
            tracing::error!("argon2: {e}");
            TakarError::new(KodeError::Database, "Gagal memproses kata sandi")
        })
}

/// Cocokkan kata sandi dengan hash tersimpan. Hash rusak dianggap tidak cocok.
pub fn sandi_cocok(sandi: &str, hash: &str) -> bool {
    if sandi.len() > SANDI_MAKS_BYTE {
        return false;
    }
    Argon2::default()
        .verify_password(sandi.as_bytes(), hash)
        .is_ok()
}

/// Hash pengganti untuk email yang tidak terdaftar, supaya waktu proses login sama.
pub fn hash_pengganti() -> &'static str {
    static HASH: OnceLock<String> = OnceLock::new();
    HASH.get_or_init(|| hash_sandi("bukan-sandi-siapa-pun").unwrap_or_default())
}

pub(crate) fn acak<const N: usize>() -> [u8; N] {
    let mut b = [0u8; N];
    getrandom::fill(&mut b).expect("sumber acak OS tidak tersedia");
    b
}

/// Token login baru (256 bit acak, base64url tanpa padding).
pub fn buat_token() -> String {
    base64::engine::general_purpose::URL_SAFE_NO_PAD.encode(acak::<32>())
}

/// SHA-256 token: yang disimpan di database.
pub fn hash_token(token: &str) -> [u8; 32] {
    Sha256::digest(token.as_bytes()).into()
}

/// Id acak 128 bit (32 karakter hex) untuk mengikat pembelian Google Play ke akun.
pub fn buat_id_tagihan() -> String {
    acak::<16>().iter().map(|b| format!("{b:02x}")).collect()
}

/// Kode 6 angka acak (000000–999999) untuk email lupa sandi / verifikasi.
/// Memakai rejection sampling supaya semua kode sama peluangnya.
pub fn buat_kode() -> String {
    const BATAS: u32 = u32::MAX - (u32::MAX % 1_000_000);
    loop {
        let n = u32::from_le_bytes(acak::<4>());
        if n < BATAS {
            return format!("{:06}", n % 1_000_000);
        }
    }
}

/// Hash kode email: diikat ke pengguna & tujuan, supaya kode untuk satu keperluan
/// tidak bisa dipakai untuk keperluan lain.
pub fn hash_kode(pengguna_id: i64, tujuan: &str, kode: &str) -> [u8; 32] {
    Sha256::digest(format!("takar-kode:{pengguna_id}:{tujuan}:{}", kode.trim()).as_bytes()).into()
}

/// Pembatas percobaan gagal per kunci (email atau IP) dalam satu jendela waktu.
pub struct PembatasPercobaan {
    maks: u32,
    jendela: Duration,
    catatan: Mutex<HashMap<String, (u32, Instant)>>,
}

impl PembatasPercobaan {
    pub fn new(maks: u32, jendela: Duration) -> Self {
        Self {
            maks,
            jendela,
            catatan: Mutex::new(HashMap::new()),
        }
    }

    /// Tolak jika kunci ini sudah terlalu sering gagal.
    pub fn cek(&self, kunci: &str) -> Hasil<()> {
        let peta = self.catatan.lock().unwrap_or_else(|e| e.into_inner());
        if let Some((jumlah, mulai)) = peta.get(kunci) {
            if *jumlah >= self.maks && mulai.elapsed() < self.jendela {
                let menit = (self.jendela - mulai.elapsed()).as_secs().div_ceil(60);
                return Err(TakarError::new(
                    KodeError::TerlaluBanyak,
                    format!("Terlalu banyak percobaan. Coba lagi dalam {menit} menit."),
                ));
            }
        }
        Ok(())
    }

    pub fn catat_gagal(&self, kunci: &str) {
        let mut peta = self.catatan.lock().unwrap_or_else(|e| e.into_inner());
        // Bersihkan catatan lama supaya memori tidak tumbuh tanpa batas.
        if peta.len() > 10_000 {
            let jendela = self.jendela;
            peta.retain(|_, (_, mulai)| mulai.elapsed() < jendela);
        }
        let isi = peta.entry(kunci.to_string()).or_insert((0, Instant::now()));
        if isi.1.elapsed() >= self.jendela {
            *isi = (0, Instant::now());
        }
        isi.0 += 1;
    }

    pub fn hapus(&self, kunci: &str) {
        let mut peta = self.catatan.lock().unwrap_or_else(|e| e.into_inner());
        peta.remove(kunci);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn kode_enam_angka_dan_hash_terikat_tujuan() {
        for _ in 0..200 {
            let k = buat_kode();
            assert_eq!(k.len(), 6);
            assert!(k.bytes().all(|b| b.is_ascii_digit()));
        }
        assert_eq!(hash_kode(1, "RESET", "123456"), hash_kode(1, "RESET", " 123456 "));
        assert_ne!(hash_kode(1, "RESET", "123456"), hash_kode(1, "VERIFIKASI", "123456"));
        assert_ne!(hash_kode(1, "RESET", "123456"), hash_kode(2, "RESET", "123456"));
    }

    #[test]
    fn email_dirapikan_dan_divalidasi() {
        assert_eq!(rapikan_email("  Ani@Contoh.ID ").unwrap(), "ani@contoh.id");
        for salah in ["", "ani", "ani@", "@contoh.id", "ani@contoh", "a b@c.id", "a@@c.id", "a@c..id", "a@.c.id"] {
            assert!(rapikan_email(salah).is_err(), "{salah}");
        }
        assert!(rapikan_email(&format!("{}@c.id", "a".repeat(65))).is_err());
    }

    #[test]
    fn aturan_sandi() {
        assert!(cek_sandi_baru("1234567").is_err());
        assert!(cek_sandi_baru("        ").is_err());
        assert!(cek_sandi_baru("rahasia1").is_ok());
        assert!(cek_sandi_baru(&"x".repeat(SANDI_MAKS_BYTE + 1)).is_err());
    }

    #[test]
    fn hash_sandi_bergaram_dan_bisa_dicocokkan() {
        let a = hash_sandi("rahasia123").unwrap();
        let b = hash_sandi("rahasia123").unwrap();
        assert!(a.starts_with("$argon2id$"));
        assert_ne!(a, b, "garam harus acak");
        assert!(sandi_cocok("rahasia123", &a));
        assert!(!sandi_cocok("rahasia124", &a));
        assert!(!sandi_cocok("rahasia123", "bukan hash"));
        assert!(!sandi_cocok("rahasia123", hash_pengganti()));
    }

    #[test]
    fn token_acak_dan_hashnya_tetap() {
        let t1 = buat_token();
        let t2 = buat_token();
        assert_ne!(t1, t2);
        assert_eq!(t1.len(), 43);
        assert_eq!(hash_token(&t1), hash_token(&t1));
        assert_ne!(hash_token(&t1), hash_token(&t2));
        let id = buat_id_tagihan();
        assert_eq!(id.len(), 32);
        assert!(id.chars().all(|c| c.is_ascii_hexdigit()));
    }

    #[test]
    fn pembatas_menolak_setelah_batas() {
        let p = PembatasPercobaan::new(3, Duration::from_secs(60));
        for _ in 0..3 {
            assert!(p.cek("ani").is_ok());
            p.catat_gagal("ani");
        }
        let e = p.cek("ani").unwrap_err();
        assert_eq!(e.kode, KodeError::TerlaluBanyak);
        assert!(p.cek("budi").is_ok(), "kunci lain tidak terpengaruh");
        p.hapus("ani");
        assert!(p.cek("ani").is_ok());
    }

    #[test]
    fn pembatas_reset_setelah_jendela() {
        let p = PembatasPercobaan::new(1, Duration::from_millis(1));
        p.catat_gagal("x");
        std::thread::sleep(Duration::from_millis(5));
        assert!(p.cek("x").is_ok());
    }
}
