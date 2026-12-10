//! Menilai data langganan dari Google Play: apakah pembelian ini memberi Pro, sampai kapan.
//! Murni (tanpa jaringan/database) supaya semua aturan bisa diuji.

use time::format_description::well_known::Rfc3339;
use time::OffsetDateTime;

use crate::error::{Hasil, KodeError, TakarError};

/// Ringkasan respons `purchases.subscriptionsv2.get` yang kita perlukan.
#[derive(Debug, Clone, PartialEq, Default)]
pub struct LanggananPlay {
    /// mis. `SUBSCRIPTION_STATE_ACTIVE`
    pub status: String,
    /// `true` jika pembelian belum di-acknowledge (harus dalam 3 hari atau dibatalkan Google).
    pub perlu_diakui: bool,
    /// `obfuscatedExternalAccountId` yang diisi aplikasi saat membeli.
    pub id_akun: Option<String>,
    /// (productId, expiryTime RFC 3339)
    pub item: Vec<(String, Option<String>)>,
}

/// Hasil penilaian: produk yang aktif dan batas waktunya (UTC).
#[derive(Debug, Clone, PartialEq)]
pub struct HakPro {
    pub produk: String,
    pub sampai: OffsetDateTime,
}

/// Status yang masih memberi akses. CANCELED = berhenti diperpanjang, tapi tetap aktif
/// sampai masa berlakunya habis.
pub const STATUS_AKTIF: [&str; 3] = [
    "SUBSCRIPTION_STATE_ACTIVE",
    "SUBSCRIPTION_STATE_IN_GRACE_PERIOD",
    "SUBSCRIPTION_STATE_CANCELED",
];

fn tidak_sah(pesan: &str) -> TakarError {
    TakarError::new(KodeError::PembelianTidakSah, pesan)
}

/// Token pembelian Google Play hanya berisi huruf, angka, `.`, `-`, `_`.
/// Dicek sebelum dipakai di URL supaya tidak bisa menyisipkan path lain.
pub fn cek_token(token: &str) -> Hasil<()> {
    let wajar = !token.is_empty()
        && token.len() <= 1000
        && token
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'-' | b'_'));
    if wajar {
        Ok(())
    } else {
        Err(tidak_sah("Data pembelian tidak valid"))
    }
}

/// Id produk Google Play: huruf kecil, angka, `.`, `_`.
pub fn cek_produk(produk: &str) -> Hasil<()> {
    let wajar = !produk.is_empty()
        && produk.len() <= 100
        && produk
            .bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || matches!(b, b'.' | b'_'));
    if wajar {
        Ok(())
    } else {
        Err(tidak_sah("Produk tidak dikenal"))
    }
}

/// Nilai langganan untuk akun dengan `id_tagihan` ini.
pub fn nilai(
    l: &LanggananPlay,
    produk_pro: &[String],
    id_tagihan: &str,
    sekarang: OffsetDateTime,
) -> Hasil<HakPro> {
    // Pembelian harus dibuat dari akun ini (bukan token milik orang lain).
    if l.id_akun.as_deref() != Some(id_tagihan) {
        return Err(tidak_sah("Pembelian ini bukan milik akun yang sedang masuk"));
    }
    if !STATUS_AKTIF.contains(&l.status.as_str()) {
        return Err(tidak_sah("Langganan tidak aktif"));
    }
    l.item
        .iter()
        .filter(|(produk, _)| produk_pro.iter().any(|p| p == produk))
        .filter_map(|(produk, sampai)| {
            let sampai = OffsetDateTime::parse(sampai.as_deref()?, &Rfc3339).ok()?;
            (sampai > sekarang).then(|| HakPro {
                produk: produk.clone(),
                sampai,
            })
        })
        .max_by_key(|h| h.sampai)
        .ok_or_else(|| tidak_sah("Langganan tidak aktif atau bukan produk Takar Pro"))
}

/// Format DATETIME MySQL (UTC), mis. `2026-12-10 08:00:00`.
pub fn ke_datetime_mysql(waktu: OffsetDateTime) -> String {
    let w = waktu.to_offset(time::UtcOffset::UTC);
    format!(
        "{:04}-{:02}-{:02} {:02}:{:02}:{:02}",
        w.year(),
        u8::from(w.month()),
        w.day(),
        w.hour(),
        w.minute(),
        w.second()
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use time::macros::datetime;

    fn contoh() -> LanggananPlay {
        LanggananPlay {
            status: "SUBSCRIPTION_STATE_ACTIVE".into(),
            perlu_diakui: true,
            id_akun: Some("abc".into()),
            item: vec![("takar_pro".into(), Some("2027-01-10T08:00:00.123Z".into()))],
        }
    }

    fn produk() -> Vec<String> {
        vec!["takar_pro".into()]
    }

    const SEKARANG: OffsetDateTime = datetime!(2026-12-10 08:00 UTC);

    #[test]
    fn langganan_aktif_memberi_pro() {
        let h = nilai(&contoh(), &produk(), "abc", SEKARANG).unwrap();
        assert_eq!(h.produk, "takar_pro");
        assert_eq!(ke_datetime_mysql(h.sampai), "2027-01-10 08:00:00");
    }

    #[test]
    fn dibatalkan_tetap_aktif_sampai_habis() {
        let mut l = contoh();
        l.status = "SUBSCRIPTION_STATE_CANCELED".into();
        assert!(nilai(&l, &produk(), "abc", SEKARANG).is_ok());
        assert!(nilai(&l, &produk(), "abc", datetime!(2027-02-01 0:00 UTC)).is_err());
    }

    #[test]
    fn ditolak() {
        // akun lain
        assert!(nilai(&contoh(), &produk(), "xyz", SEKARANG).is_err());
        let mut l = contoh();
        l.id_akun = None;
        assert!(nilai(&l, &produk(), "abc", SEKARANG).is_err());
        // status tidak aktif
        for s in ["SUBSCRIPTION_STATE_EXPIRED", "SUBSCRIPTION_STATE_ON_HOLD", "SUBSCRIPTION_STATE_PENDING", ""] {
            let mut l = contoh();
            l.status = s.into();
            assert!(nilai(&l, &produk(), "abc", SEKARANG).is_err(), "{s}");
        }
        // produk lain
        assert!(nilai(&contoh(), &["lain".into()], "abc", SEKARANG).is_err());
        // tanggal rusak / tidak ada
        let mut l = contoh();
        l.item = vec![("takar_pro".into(), Some("besok".into())), ("takar_pro".into(), None)];
        assert!(nilai(&l, &produk(), "abc", SEKARANG).is_err());
    }

    #[test]
    fn pilih_masa_berlaku_terlama() {
        let mut l = contoh();
        l.item.push(("takar_pro".into(), Some("2027-06-01T00:00:00Z".into())));
        let h = nilai(&l, &produk(), "abc", SEKARANG).unwrap();
        assert_eq!(ke_datetime_mysql(h.sampai), "2027-06-01 00:00:00");
    }

    #[test]
    fn token_dan_produk_dicek() {
        assert!(cek_token("abc.DEF-123_x").is_ok());
        for salah in ["", "a/b", "a?b", "../x", "a b", "a%2F"] {
            assert!(cek_token(salah).is_err(), "{salah}");
        }
        assert!(cek_token(&"a".repeat(1001)).is_err());
        assert!(cek_produk("takar_pro.bulanan").is_ok());
        assert!(cek_produk("Takar").is_err());
        assert!(cek_produk("a/b").is_err());
    }
}
