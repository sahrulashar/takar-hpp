//! Menjalankan server Takar.
//!
//! Konfigurasi dibaca dari environment / file `.env` (lihat `.env.example`):
//! - `DATABASE_URL`       mis. `mysql://takar:PASSWORD@127.0.0.1:3306/takar`
//! - `TAKAR_ALAMAT`       alamat server, default `127.0.0.1:8080`
//! - `TAKAR_PROXY`        `1` = di belakang Caddy (X-Forwarded-For); `cloudflare` = lewat
//!   Cloudflare Tunnel (CF-Connecting-IP)
//! - `TAKAR_PLAY_PAKET`   applicationId Android, mis. `id.takar.takar`
//! - `TAKAR_PLAY_KUNCI`   path berkas JSON service account Google Play
//! - `TAKAR_PRODUK_PRO`   id produk langganan Pro, dipisah koma, mis. `takar_pro`
//! - `TAKAR_PLAY_RTDN_KUNCI` rahasia acak (≥24 karakter) di URL notifikasi Google Play:
//!   `https://DOMAIN/api/langganan/rtdn?kunci=RAHASIA`
//! - `TAKAR_RESEND_KUNCI` API key Resend untuk mengirim email kode (kosong = hanya log)
//! - `TAKAR_EMAIL_DARI`   pengirim email, mis. `Takar <noreply@domainmu.com>`
//!
//! Perintah admin (dijalankan di server, tidak ada lewat API):
//! - `takar_server akun-baru <email> [usaha_id]` buat akun (sandi ditanya di terminal)
//! - `takar_server pro <email> <hari>`         beri Pro manual (0 = cabut)
//! - `takar_server tautkan <email> <usaha_id>` pindahkan data usaha lama ke akun
//! - `takar_server admin <email> [cabut]`    jadikan / cabut admin (halaman admin di aplikasi)
//! - `takar_server admin-2fa <email> [hapus]` buat (ulang) / hapus rahasia 2FA admin

use std::net::SocketAddr;
use std::sync::Arc;

use takar_server::api::{router, Konfigurasi, StateApp};
use takar_server::{db, keamanan};
use takar_server::play::GooglePlay;
use tracing_subscriber::EnvFilter;

type Galat = Box<dyn std::error::Error>;

#[tokio::main]
async fn main() -> Result<(), Galat> {
    dotenvy::dotenv().ok();
    tracing_subscriber::fmt()
        .with_env_filter(
            EnvFilter::try_from_default_env().unwrap_or_else(|_| EnvFilter::new("info,sqlx=warn")),
        )
        .init();
    #[allow(deprecated)]
    rustls::crypto::ring::default_provider()
        .install_default()
        .map_err(|_| "gagal memasang penyedia kripto TLS")?;

    let url = std::env::var("DATABASE_URL")
        .map_err(|_| "DATABASE_URL belum diatur. Salin server/.env.example menjadi server/.env")?;
    let pool = db::sambung(&url).await?;
    db::migrasi(&pool).await?;

    let argumen: Vec<String> = std::env::args().skip(1).collect();
    if !argumen.is_empty() {
        return perintah(&pool, &argumen).await;
    }

    let env = |k: &str| std::env::var(k).ok().filter(|v| !v.trim().is_empty());
    let konfigurasi = Konfigurasi {
        di_belakang_proxy: env("TAKAR_PROXY").is_some_and(|v| v == "1" || v == "cloudflare"),
        ip_cloudflare: env("TAKAR_PROXY").is_some_and(|v| v == "cloudflare"),
        produk_pro: env("TAKAR_PRODUK_PRO")
            .unwrap_or_default()
            .split(',')
            .map(|s| s.trim().to_string())
            .filter(|s| !s.is_empty())
            .collect(),
        play_paket: env("TAKAR_PLAY_PAKET").unwrap_or_default(),
        rtdn_kunci: env("TAKAR_PLAY_RTDN_KUNCI"),
    };
    if konfigurasi.rtdn_kunci.as_ref().is_some_and(|k| k.len() < 24) {
        return Err("TAKAR_PLAY_RTDN_KUNCI minimal 24 karakter acak".into());
    }
    let mut state = StateApp::new(pool, konfigurasi);
    match (env("TAKAR_PLAY_PAKET"), env("TAKAR_PLAY_KUNCI")) {
        (Some(paket), Some(berkas)) => {
            let kunci = std::fs::read_to_string(&berkas)
                .map_err(|e| format!("tidak bisa membaca TAKAR_PLAY_KUNCI: {e}"))?;
            state.play = Some(Arc::new(GooglePlay::baru(&paket, &kunci)?));
            if state.konfigurasi.produk_pro.is_empty() {
                return Err("TAKAR_PRODUK_PRO wajib diisi jika Google Play aktif".into());
            }
            tracing::info!("Pembayaran Google Play aktif untuk {paket}");
            if state.konfigurasi.rtdn_kunci.is_none() {
                tracing::warn!(
                    "TAKAR_PLAY_RTDN_KUNCI belum diisi: pembayaran tertunda & perpanjangan baru \
                     tercatat saat aplikasi dibuka"
                );
            }
        }
        _ => tracing::warn!("Pembayaran Google Play belum diatur (Pro hanya lewat perintah admin)"),
    }

    match (env("TAKAR_RESEND_KUNCI"), env("TAKAR_EMAIL_DARI")) {
        (Some(kunci), Some(dari)) => {
            state.email = Arc::new(takar_server::email::Resend::baru(&kunci, &dari)?);
            tracing::info!("Email kode dikirim lewat Resend sebagai {dari}");
        }
        (Some(_), None) => return Err("TAKAR_EMAIL_DARI wajib diisi jika TAKAR_RESEND_KUNCI diisi".into()),
        _ => tracing::warn!("Email belum diatur: kode lupa sandi/verifikasi hanya ditulis di log"),
    }

    if env("TAKAR_KONTAK").is_none() {
        tracing::warn!("TAKAR_KONTAK belum diisi: halaman /privasi & /hapus-akun memakai email kontak contoh");
    }

    // Refund / chargeback di Google Play diperiksa setiap jam supaya Pro-nya ikut dicabut.
    takar_server::api::langganan::pantau_pembatalan(state.clone());

    let alamat = env("TAKAR_ALAMAT").unwrap_or_else(|| "127.0.0.1:8080".into());
    let listener = tokio::net::TcpListener::bind(&alamat).await?;
    tracing::info!("Server Takar jalan di http://{alamat}");
    axum::serve(
        listener,
        router(state).into_make_service_with_connect_info::<SocketAddr>(),
    )
    .with_graceful_shutdown(async {
        tokio::signal::ctrl_c().await.ok();
        tracing::info!("Server berhenti");
    })
    .await?;
    Ok(())
}

async fn perintah(pool: &sqlx::MySqlPool, argumen: &[String]) -> Result<(), Galat> {
    let pakai = "Perintah: `akun-baru <email> [usaha_id]`, `pro <email> <hari>`, \
                 `tautkan <email> <usaha_id>`, `contoh <email>`, `admin <email> [cabut]`, \
                  atau `admin-2fa <email> [hapus]`";
    match argumen {
        [p, email, sisa @ ..] if p == "akun-baru" && sisa.len() <= 1 => {
            let email = keamanan::rapikan_email(email).map_err(|e| e.pesan)?;
            let usaha: Option<i64> = sisa
                .first()
                .map(|u| u.parse().map_err(|_| "usaha_id harus angka"))
                .transpose()?;
            // Sandi diketik di terminal tanpa ditampilkan, tidak lewat argumen/riwayat shell.
            let sandi = rpassword::prompt_password("Kata sandi baru (min. 8 karakter): ")?;
            keamanan::cek_sandi_baru(&sandi).map_err(|e| e.pesan)?;
            if rpassword::prompt_password("Ulangi kata sandi: ")? != sandi {
                return Err("Kata sandi tidak sama. Akun tidak dibuat.".into());
            }
            let hash = keamanan::hash_sandi(&sandi).map_err(|e| e.pesan)?;
            db::akun::daftar(pool, &email, &hash, &keamanan::buat_id_tagihan(), "")
                .await
                .map_err(|e| e.pesan)?;
            println!("Akun {email} dibuat.");
            if let Some(u) = usaha {
                db::akun::tautkan_usaha(pool, &email, u)
                    .await
                    .map_err(|e| format!("akun dibuat, tapi gagal menautkan usaha #{u}: {}", e.pesan))?;
                println!("Data usaha #{u} sekarang milik {email}.");
            }
        }
        [p, email, hari] if p == "pro" => {
            let hari: i64 = hari.parse().map_err(|_| "jumlah hari harus angka")?;
            db::akun::beri_pro(pool, &email.trim().to_lowercase(), hari)
                .await
                .map_err(|e| e.pesan)?;
            println!("Pro untuk {email}: {}", if hari > 0 { format!("+{hari} hari") } else { "dicabut".into() });
        }
        [p, email, usaha] if p == "tautkan" => {
            let usaha: i64 = usaha.parse().map_err(|_| "usaha_id harus angka")?;
            db::akun::tautkan_usaha(pool, &email.trim().to_lowercase(), usaha)
                .await
                .map_err(|e| e.pesan)?;
            println!("Usaha #{usaha} sekarang milik {email}");
        }
        [p, email, sisa @ ..] if p == "admin" && (sisa.is_empty() || sisa == ["cabut"]) => {
            let email = email.trim().to_lowercase();
            let jadi_admin = sisa.is_empty();
            db::admin::atur_admin(pool, &email, jadi_admin)
                .await
                .map_err(|e| e.pesan)?;
            println!(
                "{email} {}",
                if jadi_admin {
                    "sekarang admin. Aktifkan 2FA dulu: `takar_server admin-2fa <email>`, lalu buka \
                     Pengaturan → Admin di aplikasi."
                } else {
                    "bukan admin lagi."
                }
            );
        }
        [p, email, sisa @ ..] if p == "admin-2fa" && (sisa.is_empty() || sisa == ["hapus"]) => {
            let email = email.trim().to_lowercase();
            if sisa.is_empty() {
                let rahasia = keamanan::buat_rahasia_totp();
                db::admin::atur_totp(pool, &email, Some(&rahasia))
                    .await
                    .map_err(|e| e.pesan)?;
                println!("2FA admin untuk {email} dibuat. Kode lama (jika ada) tidak berlaku lagi.");
                println!("Tambahkan ke aplikasi authenticator (Google Authenticator, Aegis, 2FAS, ...):");
                println!("  Kunci (ketik manual): {}", keamanan::base32(&rahasia));
                println!("  Atau ubah alamat ini jadi QR lalu pindai: {}", keamanan::uri_totp(&email, &rahasia));
                println!("Jangan simpan kunci ini di tempat lain selain aplikasi authenticator.");
            } else {
                db::admin::atur_totp(pool, &email, None)
                    .await
                    .map_err(|e| e.pesan)?;
                println!("2FA admin {email} dihapus: halaman admin terkunci sampai `admin-2fa {email}` dijalankan lagi.");
            }
        }
        [p, email] if p == "contoh" => {
            let email = email.trim().to_lowercase();
            let akun = db::akun::cari_email(pool, &email)
                .await
                .map_err(|e| e.pesan)?
                .ok_or_else(|| format!("Akun {email} tidak ditemukan"))?;
            let r = takar_server::contoh::isi(pool, akun.usaha_id)
                .await
                .map_err(|e| e.pesan)?;
            println!(
                "Data contoh untuk {email}: +{} bahan, +{} resep{}",
                r.bahan,
                r.resep,
                if r.biaya_tetap_diisi {
                    ", biaya tetap diisi Rp1.500.000/bulan"
                } else {
                    ""
                }
            );
        }
        _ => return Err(pakai.into()),
    }
    Ok(())
}
