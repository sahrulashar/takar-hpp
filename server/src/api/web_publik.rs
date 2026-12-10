//! Halaman web publik: Kebijakan Privasi (`/privasi`), Syarat Layanan (`/syarat`), dan
//! Hapus akun (`/hapus-akun`). Wajib ada untuk Google Play (aplikasi dengan akun harus
//! punya kebijakan privasi dan halaman web untuk meminta penghapusan akun).
//!
//! Berkasnya ditanam ke binary. Isian `{{...}}` diambil dari environment saat pertama dibuka:
//! - `TAKAR_PENGELOLA`  nama pengelola (orang / badan usaha), mis. `CV Takar Nusantara`
//! - `TAKAR_KONTAK`     email kontak privasi, mis. `halo@domainmu.com`
//! - `TAKAR_BERLAKU`    tanggal kebijakan berlaku, mis. `10 Desember 2026`
//! - `CADANGAN_SIMPAN_HARI` lama backup database disimpan (sama dengan deploy/.env)

use std::sync::OnceLock;

use axum::http::{header, HeaderName};
use axum::response::{IntoResponse, Response};

use super::web_admin::CSP;

const PRIVASI: &str = include_str!("../../web/privasi.html");
const SYARAT: &str = include_str!("../../web/syarat.html");
const HAPUS_AKUN: &str = include_str!("../../web/hapus-akun.html");
const HAPUS_AKUN_JS: &str = include_str!("../../web/hapus-akun.js");
const CSS: &str = include_str!("../../web/publik.css");

fn escape_html(s: &str) -> String {
    s.chars()
        .map(|c| match c {
            '&' => "&amp;".to_string(),
            '<' => "&lt;".to_string(),
            '>' => "&gt;".to_string(),
            '"' => "&quot;".to_string(),
            '\'' => "&#39;".to_string(),
            c => c.to_string(),
        })
        .collect()
}

/// Ganti isian `{{NAMA}}` dengan nilai (sudah di-escape HTML).
pub fn isi_halaman(templat: &str, isian: &[(&str, String)]) -> String {
    isian.iter().fold(templat.to_string(), |t, (kunci, nilai)| {
        t.replace(&format!("{{{{{kunci}}}}}"), &escape_html(nilai))
    })
}

fn isian_env() -> Vec<(&'static str, String)> {
    let env = |k: &str, bawaan: &str| {
        std::env::var(k)
            .ok()
            .map(|v| v.trim().to_string())
            .filter(|v| !v.is_empty())
            .unwrap_or_else(|| bawaan.to_string())
    };
    vec![
        ("PENGELOLA", env("TAKAR_PENGELOLA", "Pengelola Takar")),
        ("KONTAK", env("TAKAR_KONTAK", "kontak@takar.invalid")),
        ("BERLAKU", env("TAKAR_BERLAKU", "10 Desember 2026")),
        ("HARI_CADANGAN", env("CADANGAN_SIMPAN_HARI", "14")),
        ("HARI_GALAT", crate::db::galat::HARI_SIMPAN.to_string()),
    ]
}

fn halaman_jadi(templat: &'static str, sel: &'static OnceLock<String>) -> &'static str {
    sel.get_or_init(|| isi_halaman(templat, &isian_env()))
}

fn berkas(tipe: &'static str, isi: impl IntoResponse) -> Response {
    (
        [
            (header::CONTENT_TYPE, tipe),
            (header::CONTENT_SECURITY_POLICY, CSP),
            (HeaderName::from_static("x-robots-tag"), "noarchive"),
        ],
        isi,
    )
        .into_response()
}

const HTML: &str = "text/html; charset=utf-8";

/// GET /privasi
pub async fn privasi() -> Response {
    static S: OnceLock<String> = OnceLock::new();
    berkas(HTML, halaman_jadi(PRIVASI, &S))
}

/// GET /syarat
pub async fn syarat() -> Response {
    static S: OnceLock<String> = OnceLock::new();
    berkas(HTML, halaman_jadi(SYARAT, &S))
}

/// GET /hapus-akun
pub async fn hapus_akun() -> Response {
    static S: OnceLock<String> = OnceLock::new();
    berkas(HTML, halaman_jadi(HAPUS_AKUN, &S))
}

/// GET /web/hapus-akun.js
pub async fn hapus_akun_js() -> Response {
    berkas("text/javascript; charset=utf-8", HAPUS_AKUN_JS)
}

/// GET /web/publik.css
pub async fn gaya() -> Response {
    berkas("text/css; charset=utf-8", CSS)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn isian_diganti_dan_di_escape() {
        let h = isi_halaman("<p>{{A}} / {{A}} / {{B}}</p>", &[("A", "x<y>&\"".into()), ("B", "ok".into())]);
        assert_eq!(h, "<p>x&lt;y&gt;&amp;&quot; / x&lt;y&gt;&amp;&quot; / ok</p>");
    }

    #[test]
    fn semua_isian_halaman_terisi() {
        for t in [PRIVASI, SYARAT, HAPUS_AKUN] {
            let h = isi_halaman(t, &isian_env());
            assert!(!h.contains("{{"), "isian tersisa di halaman");
        }
    }
}
