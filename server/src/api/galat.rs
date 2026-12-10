//! Pantauan galat: laporan crash dari aplikasi, dan pencatat otomatis respons 5xx server.

use std::any::Any;

use axum::extract::{MatchedPath, Request, State};
use axum::http::{HeaderMap, StatusCode};
use axum::middleware::Next;
use axum::response::{IntoResponse, Response};
use serde::Deserialize;

use super::akun::{sesi_opsional, IpMasuk};
use super::{JsonMasuk, StateApp};
use crate::db::galat::{self, LaporanBaru};
use crate::error::{KodeError, TakarError};

/// Detail galat 5xx yang diselipkan ke ekstensi respons oleh `TakarError::into_response`,
/// supaya pencatat bisa menyimpan penyebab aslinya (bukan hanya pesan umum ke pengguna).
#[derive(Debug, Clone)]
pub struct DetailGalat {
    pub pesan: String,
    pub rincian: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct LaporanAppDto {
    pub pesan: String,
    #[serde(default)]
    pub rincian: Option<String>,
    #[serde(default)]
    pub lokasi: Option<String>,
    #[serde(default)]
    pub versi_app: Option<String>,
    #[serde(default)]
    pub platform: Option<String>,
}

/// POST /api/galat: laporan crash dari aplikasi. Boleh tanpa login (crash bisa terjadi
/// sebelum masuk); jika token sah ikut terkirim, laporan ditautkan ke penggunanya.
pub async fn lapor(
    State(app): State<StateApp>,
    IpMasuk(ip): IpMasuk,
    headers: HeaderMap,
    JsonMasuk(dto): JsonMasuk<LaporanAppDto>,
) -> Result<StatusCode, TakarError> {
    let kunci = format!("galat-app:{ip}");
    app.pembatas_galat.cek(&kunci)?;
    app.pembatas_galat.catat_gagal(&kunci);
    if dto.pesan.trim().is_empty() {
        return Err(TakarError::validasi("Pesan galat kosong"));
    }
    let pengguna_id = sesi_opsional(&app, &headers).await;
    galat::simpan(
        &app.pool,
        LaporanBaru {
            sumber: galat::SUMBER_APP,
            pesan: dto.pesan,
            rincian: dto.rincian,
            lokasi: dto.lokasi,
            versi_app: dto.versi_app,
            platform: dto.platform,
            pengguna_id,
        },
    )
    .await?;
    Ok(StatusCode::NO_CONTENT)
}

/// Middleware: setiap respons 5xx dicatat ke `laporan_galat` (paling banyak 20 per rute
/// per 15 menit, supaya gangguan besar tidak membanjiri database).
pub async fn catat_galat_server(State(app): State<StateApp>, req: Request, next: Next) -> Response {
    let lokasi = format!(
        "{} {}",
        req.method(),
        req.extensions()
            .get::<MatchedPath>()
            .map_or("(rute tidak dikenal)", |m| m.as_str())
    );
    let resp = next.run(req).await;
    let status = resp.status();
    if !status.is_server_error() {
        return resp;
    }
    let kunci = format!("galat-server:{lokasi}");
    if app.pembatas_galat.cek(&kunci).is_ok() {
        app.pembatas_galat.catat_gagal(&kunci);
        let detail = resp.extensions().get::<DetailGalat>().cloned();
        let pool = app.pool.clone();
        tokio::spawn(async move {
            let (pesan, rincian) = match detail {
                Some(d) => (d.pesan, d.rincian),
                None => (String::new(), None),
            };
            let laporan = LaporanBaru {
                sumber: galat::SUMBER_SERVER,
                pesan: format!("{} {pesan}", status.as_u16()),
                rincian,
                lokasi: Some(lokasi),
                ..Default::default()
            };
            if let Err(e) = galat::simpan(&pool, laporan).await {
                tracing::warn!("laporan galat server tidak tersimpan: {}", e.pesan);
            }
        });
    }
    resp
}

/// Handler panic: ubah jadi respons 500 berformat `TakarError` (dan ikut tercatat).
pub fn saat_panik(err: Box<dyn Any + Send + 'static>) -> Response {
    let rinci = err
        .downcast_ref::<String>()
        .cloned()
        .or_else(|| err.downcast_ref::<&str>().map(|s| s.to_string()))
        .unwrap_or_else(|| "panic tanpa pesan".into());
    tracing::error!("panic: {rinci}");
    TakarError {
        rincian: Some(format!("panic: {rinci}")),
        ..TakarError::new(
            KodeError::Internal,
            "Terjadi kesalahan di server. Coba lagi sebentar lagi.",
        )
    }
    .into_response()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn panic_jadi_500_dengan_detail_untuk_pencatat() {
        let resp = saat_panik(Box::new(String::from("index out of bounds")));
        assert_eq!(resp.status(), StatusCode::INTERNAL_SERVER_ERROR);
        let d = resp.extensions().get::<DetailGalat>().unwrap();
        assert_eq!(d.rincian.as_deref(), Some("panic: index out of bounds"));
        let resp = saat_panik(Box::new("teks statis"));
        let d = resp.extensions().get::<DetailGalat>().unwrap();
        assert_eq!(d.rincian.as_deref(), Some("panic: teks statis"));
    }
}
