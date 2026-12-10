//! Web admin di `/admin`: tiga berkas statis yang ditanam ke dalam binary server.
//! Datanya diambil lewat `/api/admin/*` (wajib login admin), jadi halaman ini sendiri
//! tidak berisi data apa pun.

use axum::http::{header, HeaderName};
use axum::response::{IntoResponse, Response};

const HTML: &str = include_str!("../../admin_web/index.html");
const JS: &str = include_str!("../../admin_web/admin.js");
const CSS: &str = include_str!("../../admin_web/admin.css");

/// Hanya skrip, gaya, dan permintaan API ke server ini sendiri. Tidak ada skrip
/// inline / pihak ketiga, tidak boleh dibingkai situs lain.
pub const CSP: &str = "default-src 'none'; script-src 'self'; style-src 'self'; \
     img-src 'self' data:; connect-src 'self'; base-uri 'none'; form-action 'none'; \
     frame-ancestors 'none'";

fn berkas(tipe: &'static str, isi: &'static str) -> Response {
    (
        [
            (header::CONTENT_TYPE, tipe),
            (header::CONTENT_SECURITY_POLICY, CSP),
            (HeaderName::from_static("x-robots-tag"), "noindex, nofollow"),
        ],
        isi,
    )
        .into_response()
}

/// GET /admin
pub async fn halaman() -> Response {
    berkas("text/html; charset=utf-8", HTML)
}

/// GET /admin/admin.js
pub async fn skrip() -> Response {
    berkas("text/javascript; charset=utf-8", JS)
}

/// GET /admin/admin.css
pub async fn gaya() -> Response {
    berkas("text/css; charset=utf-8", CSS)
}
