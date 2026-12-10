//! Pengiriman email (kode lupa sandi & verifikasi).
//!
//! Produksi memakai Resend (https://resend.com) lewat HTTP API. Tanpa konfigurasi,
//! email hanya dicatat di log server: cukup untuk mencoba di PC, jangan dipakai di produksi.

use std::time::Duration;

use serde::Serialize;

use crate::error::{KodeError, TakarError};
use crate::play::MasaDepan;

/// Satu email teks biasa.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Email {
    pub ke: String,
    pub subjek: String,
    pub isi: String,
}

/// Tujuan pengiriman email. Di test diganti tiruan yang menyimpan email di memori.
pub trait PengirimEmail: Send + Sync {
    fn kirim<'a>(&'a self, email: &'a Email) -> MasaDepan<'a, ()>;
}

/// Mode pengembangan: email tidak dikirim, hanya dicatat di log.
pub struct EmailLog;

impl PengirimEmail for EmailLog {
    fn kirim<'a>(&'a self, email: &'a Email) -> MasaDepan<'a, ()> {
        Box::pin(async move {
            tracing::warn!(
                "EMAIL (belum dikirim, layanan email belum diatur) ke {}: {} | {}",
                email.ke,
                email.subjek,
                email.isi.replace('\n', " ")
            );
            Ok(())
        })
    }
}

/// Kirim lewat Resend. `dari` mis. `Takar <noreply@domainmu.com>` (domain harus
/// sudah diverifikasi di Resend).
pub struct Resend {
    kunci: String,
    dari: String,
    http: reqwest::Client,
}

impl Resend {
    pub fn baru(kunci: &str, dari: &str) -> Result<Self, String> {
        let http = reqwest::Client::builder()
            .timeout(Duration::from_secs(15))
            .build()
            .map_err(|e| format!("klien HTTP email: {e}"))?;
        Ok(Self {
            kunci: kunci.trim().to_string(),
            dari: dari.trim().to_string(),
            http,
        })
    }
}

#[derive(Serialize)]
struct BodyResend<'a> {
    from: &'a str,
    to: [&'a str; 1],
    subject: &'a str,
    text: &'a str,
}

impl PengirimEmail for Resend {
    fn kirim<'a>(&'a self, email: &'a Email) -> MasaDepan<'a, ()> {
        Box::pin(async move {
            let gagal = |rinci: String| {
                tracing::error!("kirim email gagal: {rinci}");
                TakarError::new(
                    KodeError::EmailGagal,
                    "Email belum bisa dikirim. Coba lagi beberapa saat lagi.",
                )
            };
            let jawab = self
                .http
                .post("https://api.resend.com/emails")
                .bearer_auth(&self.kunci)
                .json(&BodyResend {
                    from: &self.dari,
                    to: [&email.ke],
                    subject: &email.subjek,
                    text: &email.isi,
                })
                .send()
                .await
                .map_err(|e| gagal(e.to_string()))?;
            if !jawab.status().is_success() {
                let status = jawab.status();
                let teks = jawab.text().await.unwrap_or_default();
                return Err(gagal(format!(
                    "{status}: {}",
                    teks.chars().take(300).collect::<String>()
                )));
            }
            Ok(())
        })
    }
}

/// Isi email kode lupa sandi.
pub fn email_reset(ke: &str, kode: &str) -> Email {
    Email {
        ke: ke.to_string(),
        subjek: format!("{kode} adalah kode reset kata sandi Takar"),
        isi: format!(
            "Halo,\n\nKode untuk mengatur ulang kata sandi Takar-mu:\n\n    {kode}\n\n\
             Kode berlaku 15 menit. Jangan berikan kode ini kepada siapa pun, termasuk \
             yang mengaku dari Takar.\n\nJika kamu tidak meminta reset kata sandi, abaikan \
             email ini. Kata sandimu tetap aman.\n\n- Takar"
        ),
    }
}

/// Isi email kode verifikasi.
pub fn email_verifikasi(ke: &str, kode: &str) -> Email {
    Email {
        ke: ke.to_string(),
        subjek: format!("{kode} adalah kode verifikasi email Takar"),
        isi: format!(
            "Halo,\n\nMasukkan kode ini di aplikasi Takar untuk memverifikasi emailmu:\n\n    \
             {kode}\n\nKode berlaku 15 menit. Email yang terverifikasi dipakai untuk \
             memulihkan akun jika kamu lupa kata sandi.\n\n- Takar"
        ),
    }
}
