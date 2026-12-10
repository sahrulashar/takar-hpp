//! Klien Google Play Developer API untuk memeriksa langganan.
//!
//! Butuh service account (berkas JSON) yang diberi akses "View financial data" dan
//! "Manage orders and subscriptions" di Play Console. Lihat PANDUAN-INSTAL.md.

use std::future::Future;
use std::pin::Pin;
use std::sync::Mutex;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use serde::{Deserialize, Serialize};

use crate::domain::langganan::{cek_produk, cek_token, LanggananPlay};
use crate::error::{Hasil, KodeError, TakarError};

pub type MasaDepan<'a, T> = Pin<Box<dyn Future<Output = Hasil<T>> + Send + 'a>>;

/// Sumber data langganan. Di test diganti tiruan.
pub trait PemeriksaPlay: Send + Sync {
    fn periksa<'a>(&'a self, token: &'a str) -> MasaDepan<'a, LanggananPlay>;
    fn akui<'a>(&'a self, produk: &'a str, token: &'a str) -> MasaDepan<'a, ()>;
    /// Pembelian yang dibatalkan, di-refund, atau di-chargeback dalam 30 hari terakhir
    /// (Voided Purchases API): `(token pembelian, waktu dibatalkan dalam milidetik unix)`.
    fn dibatalkan(&self) -> MasaDepan<'_, Vec<(String, i64)>> {
        Box::pin(async { Ok(Vec::new()) })
    }
}

#[derive(Deserialize)]
struct AkunLayanan {
    client_email: String,
    private_key: String,
    #[serde(default = "token_uri_bawaan")]
    token_uri: String,
}

fn token_uri_bawaan() -> String {
    "https://oauth2.googleapis.com/token".into()
}

pub struct GooglePlay {
    paket: String,
    akun: AkunLayanan,
    http: reqwest::Client,
    /// (access token, berlaku sampai detik unix)
    akses: Mutex<Option<(String, u64)>>,
}

fn tidak_tersedia() -> TakarError {
    TakarError::new(
        KodeError::PembayaranTidakTersedia,
        "Google Play sedang tidak bisa dihubungi. Coba lagi sebentar lagi.",
    )
}

fn detik_sekarang() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

impl GooglePlay {
    /// `paket` = applicationId Android, `kunci_json` = isi berkas service account.
    pub fn baru(paket: &str, kunci_json: &str) -> Result<Self, String> {
        let akun: AkunLayanan =
            serde_json::from_str(kunci_json).map_err(|e| format!("kunci service account: {e}"))?;
        if !akun.token_uri.starts_with("https://") {
            return Err("token_uri service account harus https".into());
        }
        let http = reqwest::Client::builder()
            .timeout(Duration::from_secs(15))
            .https_only(true)
            .build()
            .map_err(|e| e.to_string())?;
        Ok(Self {
            paket: paket.to_string(),
            akun,
            http,
            akses: Mutex::new(None),
        })
    }

    async fn token_akses(&self) -> Hasil<String> {
        if let Some((t, sampai)) = self.akses.lock().unwrap_or_else(|e| e.into_inner()).clone() {
            if detik_sekarang() + 60 < sampai {
                return Ok(t);
            }
        }
        #[derive(Serialize)]
        struct Klaim<'a> {
            iss: &'a str,
            scope: &'a str,
            aud: &'a str,
            iat: u64,
            exp: u64,
        }
        let iat = detik_sekarang();
        let klaim = Klaim {
            iss: &self.akun.client_email,
            scope: "https://www.googleapis.com/auth/androidpublisher",
            aud: &self.akun.token_uri,
            iat,
            exp: iat + 3600,
        };
        let kunci = jsonwebtoken::EncodingKey::from_rsa_pem(self.akun.private_key.as_bytes())
            .map_err(|e| {
                tracing::error!("kunci service account rusak: {e}");
                tidak_tersedia()
            })?;
        let jwt = jsonwebtoken::encode(
            &jsonwebtoken::Header::new(jsonwebtoken::Algorithm::RS256),
            &klaim,
            &kunci,
        )
        .map_err(|e| {
            tracing::error!("jwt: {e}");
            tidak_tersedia()
        })?;

        #[derive(Deserialize)]
        struct Balasan {
            access_token: String,
            expires_in: u64,
        }
        let b: Balasan = self
            .http
            .post(&self.akun.token_uri)
            .header("content-type", "application/x-www-form-urlencoded")
            .body(format!(
                "grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion={jwt}"
            ))
            .send()
            .await
            .and_then(|r| r.error_for_status())
            .map_err(|e| {
                tracing::error!("token Google: {e}");
                tidak_tersedia()
            })?
            .json()
            .await
            .map_err(|_| tidak_tersedia())?;
        *self.akses.lock().unwrap_or_else(|e| e.into_inner()) =
            Some((b.access_token.clone(), iat + b.expires_in));
        Ok(b.access_token)
    }
}

#[derive(Deserialize, Default)]
#[serde(rename_all = "camelCase", default)]
struct RespLangganan {
    subscription_state: String,
    acknowledgement_state: String,
    external_account_identifiers: Option<IdAkun>,
    line_items: Vec<Baris>,
}

#[derive(Deserialize, Default)]
#[serde(rename_all = "camelCase", default)]
struct IdAkun {
    obfuscated_external_account_id: Option<String>,
}

#[derive(Deserialize, Default)]
#[serde(rename_all = "camelCase", default)]
struct Baris {
    product_id: String,
    expiry_time: Option<String>,
}

#[derive(Deserialize, Default)]
#[serde(rename_all = "camelCase", default)]
struct RespDibatalkan {
    voided_purchases: Vec<Dibatalkan>,
    token_pagination: Option<Halaman>,
}

#[derive(Deserialize, Default)]
#[serde(rename_all = "camelCase", default)]
struct Dibatalkan {
    purchase_token: String,
    /// Google mengirim angka int64 sebagai string JSON.
    voided_time_millis: String,
}

#[derive(Deserialize, Default)]
#[serde(rename_all = "camelCase", default)]
struct Halaman {
    next_page_token: Option<String>,
}

const API: &str = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications";

impl PemeriksaPlay for GooglePlay {
    fn periksa<'a>(&'a self, token: &'a str) -> MasaDepan<'a, LanggananPlay> {
        Box::pin(async move {
            cek_token(token)?;
            let akses = self.token_akses().await?;
            let url = format!(
                "{API}/{}/purchases/subscriptionsv2/tokens/{token}",
                self.paket
            );
            let resp = self
                .http
                .get(url)
                .bearer_auth(akses)
                .send()
                .await
                .map_err(|e| {
                    tracing::error!("Google Play: {e}");
                    tidak_tersedia()
                })?;
            let status = resp.status();
            if status == reqwest::StatusCode::NOT_FOUND
                || status == reqwest::StatusCode::BAD_REQUEST
                || status == reqwest::StatusCode::GONE
            {
                return Err(TakarError::new(
                    KodeError::PembelianTidakSah,
                    "Pembelian tidak ditemukan di Google Play",
                ));
            }
            if !status.is_success() {
                tracing::error!("Google Play membalas {status}");
                return Err(tidak_tersedia());
            }
            let r: RespLangganan = resp.json().await.map_err(|_| tidak_tersedia())?;
            Ok(LanggananPlay {
                status: r.subscription_state,
                perlu_diakui: r.acknowledgement_state == "ACKNOWLEDGEMENT_STATE_PENDING",
                id_akun: r
                    .external_account_identifiers
                    .and_then(|i| i.obfuscated_external_account_id),
                item: r
                    .line_items
                    .into_iter()
                    .map(|b| (b.product_id, b.expiry_time))
                    .collect(),
            })
        })
    }

    fn akui<'a>(&'a self, produk: &'a str, token: &'a str) -> MasaDepan<'a, ()> {
        Box::pin(async move {
            cek_token(token)?;
            cek_produk(produk)?;
            let akses = self.token_akses().await?;
            let url = format!(
                "{API}/{}/purchases/subscriptions/{produk}/tokens/{token}:acknowledge",
                self.paket
            );
            self.http
                .post(url)
                .bearer_auth(akses)
                .json(&serde_json::json!({}))
                .send()
                .await
                .and_then(|r| r.error_for_status())
                .map_err(|e| {
                    tracing::error!("acknowledge Google Play: {e}");
                    tidak_tersedia()
                })?;
            Ok(())
        })
    }

    fn dibatalkan(&self) -> MasaDepan<'_, Vec<(String, i64)>> {
        Box::pin(async move {
            let akses = self.token_akses().await?;
            let url = format!("{API}/{}/purchases/voidedpurchases", self.paket);
            let mut hasil = Vec::new();
            let mut halaman: Option<String> = None;
            // type=1: termasuk langganan. Tanpa startTime = 30 hari terakhir (batas Google).
            for _ in 0..50 {
                let mut alamat = reqwest::Url::parse(&url).map_err(|_| tidak_tersedia())?;
                {
                    let mut q = alamat.query_pairs_mut();
                    q.append_pair("type", "1").append_pair("maxResults", "1000");
                    if let Some(h) = &halaman {
                        q.append_pair("token", h);
                    }
                }
                let r: RespDibatalkan = self
                    .http
                    .get(alamat)
                    .bearer_auth(&akses)
                    .send()
                    .await
                    .and_then(|r| r.error_for_status())
                    .map_err(|e| {
                        tracing::error!("voided purchases Google Play: {e}");
                        tidak_tersedia()
                    })?
                    .json()
                    .await
                    .map_err(|_| tidak_tersedia())?;
                hasil.extend(r.voided_purchases.into_iter().filter_map(|v| {
                    Some((v.purchase_token, v.voided_time_millis.parse().ok()?))
                }));
                halaman = r.token_pagination.and_then(|t| t.next_page_token);
                if halaman.is_none() {
                    break;
                }
            }
            Ok(hasil)
        })
    }
}
