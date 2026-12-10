//! REST API (JSON) untuk aplikasi Flutter. Merangkai `db/` + `domain/` lalu mengembalikan DTO.
//!
//! Error selalu dikirim sebagai `{"kode": "...", "pesan": "..."}` dengan status HTTP yang sesuai.

pub mod admin;
pub mod akun;
pub mod bahan;
pub mod cadangan;
pub mod dashboard;
pub mod dto;
pub mod fase5;
pub mod galat;
pub mod harga;
pub mod kalkulasi;
pub mod kartu_pdf;
pub mod langganan;
pub mod pengaturan;
pub mod referensi;
pub mod resep;
pub mod web_admin;
pub mod web_publik;

use axum::extract::rejection::{JsonRejection, PathRejection, QueryRejection};
use axum::extract::{DefaultBodyLimit, FromRequest, FromRequestParts};
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use axum::routing::{get, post, put};
use axum::{Json, Router};
use std::sync::Arc;
use std::time::Duration;

use sqlx::mysql::MySqlPool;
use axum::http::{header, HeaderValue};
use tokio::sync::Semaphore;
use tower_http::catch_panic::CatchPanicLayer;
use tower_http::set_header::SetResponseHeaderLayer;
use tower_http::timeout::TimeoutLayer;

use crate::email::{EmailLog, PengirimEmail};
use crate::error::{KodeError, TakarError};
use crate::keamanan::PembatasPercobaan;
use crate::play::PemeriksaPlay;

pub use akun::Sesi;

/// Pengaturan server yang dibaca saat mulai (lihat `main.rs`).
#[derive(Debug, Clone, Default)]
pub struct Konfigurasi {
    /// Server di belakang reverse proxy tepercaya (Caddy): IP diambil dari X-Forwarded-For.
    pub di_belakang_proxy: bool,
    /// Di belakang Cloudflare (Tunnel): IP diambil dari `CF-Connecting-IP` yang diisi
    /// Cloudflare, dengan cadangan X-Forwarded-For. `TAKAR_PROXY=cloudflare`.
    pub ip_cloudflare: bool,
    /// Id produk langganan Google Play yang memberi Pro.
    pub produk_pro: Vec<String>,
    /// applicationId Android (`TAKAR_PLAY_PAKET`), untuk mencocokkan notifikasi Google Play.
    pub play_paket: String,
    /// Rahasia di URL notifikasi Google Play (`TAKAR_PLAY_RTDN_KUNCI`). `None` = nonaktif.
    pub rtdn_kunci: Option<String>,
}

#[derive(Clone)]
pub struct StateApp {
    pub pool: MySqlPool,
    pub konfigurasi: Arc<Konfigurasi>,
    /// Percobaan gagal per email+IP (masuk) atau per akun (aksi lain): 10 per 15 menit.
    pub pembatas: Arc<PembatasPercobaan>,
    /// Gagal masuk per email dari semua IP: 100 per 15 menit (rem serangan tersebar,
    /// tanpa membuat pemilik akun mudah terkunci oleh satu penyerang).
    pub pembatas_akun: Arc<PembatasPercobaan>,
    /// Percobaan per alamat IP: 30 per 15 menit.
    pub pembatas_ip: Arc<PembatasPercobaan>,
    /// Laporan galat per IP (app) / per rute (server): 20 per 15 menit.
    pub pembatas_galat: Arc<PembatasPercobaan>,
    /// Semua permintaan yang sudah masuk, per akun: 300 per menit.
    pub pembatas_permintaan: Arc<PembatasPercobaan>,
    /// Pekerjaan berat per akun (PDF, backup, pulihkan): 30 per 10 menit.
    pub pembatas_berat: Arc<PembatasPercobaan>,
    /// Batas Argon2 yang berjalan bersamaan.
    pub antrean_hash: Arc<Semaphore>,
    /// Pemeriksa pembelian Google Play. `None` = pembayaran belum dikonfigurasi.
    pub play: Option<Arc<dyn PemeriksaPlay>>,
    /// Pengirim email kode (lupa sandi & verifikasi). Bawaan: hanya dicatat di log.
    pub email: Arc<dyn PengirimEmail>,
}

impl StateApp {
    pub fn new(pool: MySqlPool, konfigurasi: Konfigurasi) -> Self {
        let jendela = Duration::from_secs(15 * 60);
        Self {
            pool,
            konfigurasi: Arc::new(konfigurasi),
            pembatas: Arc::new(PembatasPercobaan::new(10, jendela)),
            pembatas_akun: Arc::new(PembatasPercobaan::new(100, jendela)),
            pembatas_ip: Arc::new(PembatasPercobaan::new(30, jendela)),
            pembatas_galat: Arc::new(PembatasPercobaan::new(20, jendela)),
            pembatas_permintaan: Arc::new(PembatasPercobaan::new(300, Duration::from_secs(60))),
            pembatas_berat: Arc::new(PembatasPercobaan::new(30, Duration::from_secs(10 * 60))),
            antrean_hash: Arc::new(Semaphore::new(4)),
            play: None,
            email: Arc::new(EmailLog),
        }
    }
}

pub type HasilApi<T> = Result<Json<T>, TakarError>;

/// Ukuran body maksimal untuk permintaan biasa (1 MB).
const BATAS_BODY: usize = 1024 * 1024;

/// Ukuran maksimal berkas cadangan yang diterima (20 MB).
const BATAS_CADANGAN: usize = 20 * 1024 * 1024;

pub fn router(state: StateApp) -> Router {
    let api = Router::new()
        .route("/kesehatan", get(referensi::kesehatan))
        .route("/akun", get(akun::info))
        .route("/akun/daftar", post(akun::daftar))
        .route("/akun/masuk", post(akun::masuk))
        .route("/akun/keluar", post(akun::keluar))
        .route("/akun/sandi", put(akun::ganti_sandi))
        .route("/akun/hapus", post(akun::hapus))
        .route("/akun/lupa-sandi", post(akun::lupa_sandi))
        .route("/akun/reset-sandi", post(akun::reset_sandi))
        .route("/akun/verifikasi", post(akun::verifikasi))
        .route("/akun/verifikasi/kirim", post(akun::kirim_verifikasi))
        .route("/langganan/google", post(langganan::google))
        .route("/langganan/rtdn", post(langganan::rtdn))
        .route("/galat", post(galat::lapor))
        .route("/admin/2fa", get(admin::status_2fa).post(admin::verifikasi_2fa))
        .route("/admin/ringkasan", get(admin::ringkasan))
        .route("/admin/pengguna", get(admin::daftar_pengguna))
        .route("/admin/pengguna/{id}/pro", post(admin::atur_pro))
        .route("/admin/pengguna/{id}/keluarkan", post(admin::keluarkan))
        .route("/admin/pengguna/{id}/kirim-reset", post(admin::kirim_reset))
        .route(
            "/admin/galat",
            get(admin::daftar_galat).delete(admin::bersihkan_galat),
        )
        .route("/admin/log", get(admin::log))
        .route("/dashboard", get(dashboard::dashboard))
        .route("/referensi", get(referensi::referensi))
        .route(
            "/pengaturan",
            get(pengaturan::ambil).put(pengaturan::simpan),
        )
        .route(
            "/channel",
            get(pengaturan::daftar_channel).post(pengaturan::tambah_channel),
        )
        .route(
            "/channel/{id}",
            put(pengaturan::ubah_channel).delete(pengaturan::hapus_channel),
        )
        .route("/bahan", get(bahan::daftar).post(bahan::tambah))
        .route(
            "/bahan/{id}",
            get(bahan::ambil).put(bahan::ubah).delete(bahan::hapus),
        )
        .route("/bahan/harga-massal", post(bahan::harga_massal))
        .route("/bahan/{id}/riwayat", get(bahan::riwayat))
        .route("/resep", get(resep::daftar).post(resep::tambah))
        .route(
            "/resep/{id}",
            get(resep::ambil).put(resep::ubah).delete(resep::hapus),
        )
        .route("/resep/{id}/hpp", get(kalkulasi::hpp_resep))
        .route("/resep/{id}/harga", get(harga::harga_resep))
        .route("/resep/{id}/harga-jual", put(harga::simpan_harga_jual))
        .route("/resep/{id}/bep", get(fase5::bep_resep))
        .route("/resep/{id}/pdf", get(kartu_pdf::kartu))
        .route("/simulasi", get(fase5::simulasi))
        .route("/hitung/hpp-draf", post(kalkulasi::hpp_draf))
        .route("/hitung/biaya-bahan", post(kalkulasi::biaya_bahan))
        .route(
            "/cadangan",
            get(cadangan::ekspor)
                .post(cadangan::pulihkan)
                .layer(DefaultBodyLimit::max(BATAS_CADANGAN)),
        )
        // Panic → 500 berformat TakarError; semua 5xx lalu dicatat ke laporan galat.
        .layer(CatchPanicLayer::custom(galat::saat_panik))
        .layer(axum::middleware::from_fn_with_state(
            state.clone(),
            galat::catat_galat_server,
        ));

    Router::new()
        .nest("/api", api)
        // Web admin (berkas statis; datanya lewat /api/admin/* yang wajib login admin).
        .route("/admin", get(web_admin::halaman))
        .route("/admin/", get(web_admin::halaman))
        .route("/admin/admin.js", get(web_admin::skrip))
        .route("/admin/admin.css", get(web_admin::gaya))
        // Halaman publik (wajib untuk Google Play): privasi, syarat, hapus akun lewat web.
        .route("/privasi", get(web_publik::privasi))
        .route("/syarat", get(web_publik::syarat))
        .route("/hapus-akun", get(web_publik::hapus_akun))
        .route("/web/hapus-akun.js", get(web_publik::hapus_akun_js))
        .route("/web/publik.css", get(web_publik::gaya))
        .fallback(tidak_dikenal)
        // Lapisan keamanan untuk semua respons.
        .layer(DefaultBodyLimit::max(BATAS_BODY))
        .layer(SetResponseHeaderLayer::overriding(
            header::X_CONTENT_TYPE_OPTIONS,
            HeaderValue::from_static("nosniff"),
        ))
        .layer(SetResponseHeaderLayer::overriding(
            header::CACHE_CONTROL,
            HeaderValue::from_static("no-store"),
        ))
        .layer(SetResponseHeaderLayer::overriding(
            header::X_FRAME_OPTIONS,
            HeaderValue::from_static("DENY"),
        ))
        .layer(SetResponseHeaderLayer::overriding(
            header::REFERRER_POLICY,
            HeaderValue::from_static("no-referrer"),
        ))
        // Browser wajib HTTPS untuk domain ini selama setahun. Lewat Cloudflare Tunnel
        // tidak ada Caddy yang menambahkannya. Diabaikan browser jika diakses lewat http
        // (server di PC / jaringan lokal), jadi aman dipasang selalu.
        .layer(SetResponseHeaderLayer::if_not_present(
            header::STRICT_TRANSPORT_SECURITY,
            HeaderValue::from_static("max-age=31536000"),
        ))
        .layer(TimeoutLayer::with_status_code(
            StatusCode::REQUEST_TIMEOUT,
            Duration::from_secs(30),
        ))
        .with_state(state)
}

async fn tidak_dikenal() -> TakarError {
    TakarError::tidak_ditemukan("Alamat API tidak dikenal")
}

impl IntoResponse for TakarError {
    fn into_response(self) -> Response {
        let status = match self.kode {
            KodeError::Validasi
            | KodeError::SatuanTidakDikenal
            | KodeError::SatuanTidakCocok
            | KodeError::MarginKomisiTerlaluBesar
            | KodeError::SiklusResep => StatusCode::UNPROCESSABLE_ENTITY,
            KodeError::TidakDitemukan => StatusCode::NOT_FOUND,
            KodeError::NamaSudahAda | KodeError::MasihDipakai => StatusCode::CONFLICT,
            KodeError::Database | KodeError::Internal => StatusCode::INTERNAL_SERVER_ERROR,
            KodeError::BelumMasuk | KodeError::MasukGagal => StatusCode::UNAUTHORIZED,
            KodeError::EmailSudahTerdaftar | KodeError::PembelianSudahDipakai => {
                StatusCode::CONFLICT
            }
            KodeError::TerlaluBanyak => StatusCode::TOO_MANY_REQUESTS,
            KodeError::TerlaluBesar => StatusCode::PAYLOAD_TOO_LARGE,
            KodeError::KhususPro => StatusCode::PAYMENT_REQUIRED,
            KodeError::PembelianTidakSah => StatusCode::UNPROCESSABLE_ENTITY,
            KodeError::KodeTidakSah => StatusCode::UNPROCESSABLE_ENTITY,
            KodeError::EmailGagal => StatusCode::SERVICE_UNAVAILABLE,
            KodeError::PerluKodeAdmin => StatusCode::FORBIDDEN,
            KodeError::PembayaranTidakTersedia => StatusCode::SERVICE_UNAVAILABLE,
        };
        let detail = status.is_server_error().then(|| galat::DetailGalat {
            pesan: self.pesan.clone(),
            rincian: self.rincian.clone(),
        });
        let mut resp = (status, Json(self)).into_response();
        if let Some(d) = detail {
            resp.extensions_mut().insert(d);
        }
        resp
    }
}

/// Seperti `Json`, tapi kalau body-nya rusak, error-nya tetap berformat `TakarError`.
#[derive(FromRequest)]
#[from_request(via(Json), rejection(TakarError))]
pub struct JsonMasuk<T>(pub T);

impl From<JsonRejection> for TakarError {
    fn from(r: JsonRejection) -> Self {
        if r.status() == StatusCode::PAYLOAD_TOO_LARGE {
            return TakarError::new(KodeError::TerlaluBesar, "Data yang dikirim terlalu besar");
        }
        TakarError::validasi(format!("Data yang dikirim tidak valid ({})", r.body_text()))
    }
}

/// Seperti `Path`, tapi kalau id-nya bukan angka, error-nya tetap berformat `TakarError`.
#[derive(FromRequestParts)]
#[from_request(via(axum::extract::Path), rejection(TakarError))]
pub struct IdPath<T>(pub T);

impl From<PathRejection> for TakarError {
    fn from(_: PathRejection) -> Self {
        TakarError::validasi("Alamat tidak valid: id harus berupa angka")
    }
}

/// Seperti `Query`, tapi kalau parameternya rusak, error-nya tetap berformat `TakarError`.
#[derive(FromRequestParts)]
#[from_request(via(axum::extract::Query), rejection(TakarError))]
pub struct QueryMasuk<T>(pub T);

impl From<QueryRejection> for TakarError {
    fn from(_: QueryRejection) -> Self {
        TakarError::validasi("Parameter alamat tidak valid")
    }
}
