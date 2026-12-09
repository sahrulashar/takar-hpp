//! Endpoint pendukung: cek kesehatan server & data referensi (satuan, kategori).

use axum::extract::State;
use axum::Json;
use serde_json::{json, Value};

use crate::api::dto::{ReferensiDto, SatuanDto};
use crate::api::{HasilApi, StateApp};
use crate::domain::model::{KATEGORI_BAHAN, KATEGORI_RESEP};
use crate::domain::satuan::{Dimensi, Satuan};

/// GET /api/kesehatan
pub async fn kesehatan(State(app): State<StateApp>) -> HasilApi<Value> {
    sqlx::query("SELECT 1").execute(&app.pool).await?;
    Ok(Json(json!({ "status": "ok", "database": "ok" })))
}

/// GET /api/referensi
pub async fn referensi() -> Json<ReferensiDto> {
    let satuan = Satuan::SEMUA
        .iter()
        .map(|s| SatuanDto {
            kode: s.kode().to_string(),
            dimensi: match s.dimensi() {
                Dimensi::Berat => "berat",
                Dimensi::Volume => "volume",
                Dimensi::Jumlah => "jumlah",
            }
            .to_string(),
            satuan_dasar: s.dimensi().satuan_dasar().kode().to_string(),
            perkiraan: s.perkiraan(),
        })
        .collect();
    Json(ReferensiDto {
        satuan,
        kategori_bahan: KATEGORI_BAHAN.iter().map(|k| k.to_string()).collect(),
        kategori_resep: KATEGORI_RESEP.iter().map(|k| k.to_string()).collect(),
    })
}
