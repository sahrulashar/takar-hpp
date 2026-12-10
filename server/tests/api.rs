//! Test REST API dari ujung ke ujung: HTTP → handler → MySQL → JSON.
//! Setiap test mendapat database MySQL sementara sendiri (#[sqlx::test]).

use axum::body::Body;
use axum::http::{Request, StatusCode};
use axum::Router;
use http_body_util::BodyExt;
use serde_json::{json, Value};
use sqlx::MySqlPool;
use tower::ServiceExt;

use takar_server::api::{router, StateApp};
use takar_server::db;

async fn siapkan(pool: MySqlPool) -> Router {
    let usaha_id = db::usaha::buat(&pool, "Usaha uji").await.unwrap();
    router(StateApp { pool, usaha_id })
}

async fn kirim(app: &Router, metode: &str, uri: &str, body: Option<Value>) -> (StatusCode, Value) {
    let mut req = Request::builder().method(metode).uri(uri);
    let body = match body {
        Some(v) => {
            req = req.header("content-type", "application/json");
            Body::from(v.to_string())
        }
        None => Body::empty(),
    };
    let res = app.clone().oneshot(req.body(body).unwrap()).await.unwrap();
    let status = res.status();
    let bytes = res.into_body().collect().await.unwrap().to_bytes();
    let json = if bytes.is_empty() {
        Value::Null
    } else {
        serde_json::from_slice(&bytes).unwrap()
    };
    (status, json)
}

async fn tambah_bahan(app: &Router, nama: &str, harga: i64, jumlah: f64, satuan: &str) -> i64 {
    let (status, b) = kirim(
        app,
        "POST",
        "/api/bahan",
        Some(json!({
            "nama": nama, "kategori": "Lainnya",
            "harga_beli": harga, "jumlah_beli": jumlah, "satuan_beli": satuan
        })),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED, "{b}");
    b["id"].as_i64().unwrap()
}

fn resep_nastar(ids: &[i64; 5], mentega_gram: f64) -> Value {
    json!({
        "nama": "Nastar",
        "kategori": "Kue",
        "hasil_jumlah": 4,
        "hasil_satuan": "toples",
        "harga_jual": 30500,
        "item": [
            { "bahan_id": ids[0], "jumlah": 500, "satuan": "g" },
            { "bahan_id": ids[1], "jumlah": mentega_gram, "satuan": "g" },
            { "bahan_id": ids[2], "jumlah": 100, "satuan": "g" },
            { "bahan_id": ids[3], "jumlah": 3, "satuan": "butir" },
            { "bahan_id": ids[4], "jumlah": 300, "satuan": "g" }
        ],
        "biaya_lain": [
            { "nama": "Gas & listrik", "nominal": 5000, "basis": "PER_BATCH" },
            { "nama": "Toples + label", "nominal": 4500, "basis": "PER_PORSI" }
        ]
    })
}

async fn isi_nastar(app: &Router) -> ([i64; 5], i64) {
    let ids = [
        tambah_bahan(app, "Tepung terigu", 14_000, 1.0, "kg").await,
        tambah_bahan(app, "Mentega", 80_000, 1.0, "kg").await,
        tambah_bahan(app, "Gula halus", 9_000, 500.0, "g").await,
        tambah_bahan(app, "Telur", 2_000, 1.0, "butir").await,
        tambah_bahan(app, "Selai nanas", 25_000, 500.0, "g").await,
    ];
    let (status, r) = kirim(app, "POST", "/api/resep", Some(resep_nastar(&ids, 250.0))).await;
    assert_eq!(status, StatusCode::CREATED, "{r}");
    (ids, r["id"].as_i64().unwrap())
}

#[sqlx::test]
async fn nastar_lewat_api(pool: MySqlPool) {
    let app = siapkan(pool).await;
    let (ids, resep_id) = isi_nastar(&app).await;

    let (status, hpp) = kirim(&app, "GET", &format!("/api/resep/{resep_id}/hpp"), None).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(hpp["total_bahan"], 49_800);
    assert_eq!(hpp["hpp_batch"], 54_800);
    assert_eq!(hpp["hpp_per_porsi"], 18_200);
    assert_eq!(hpp["komponen"][0]["nama"], "Tepung terigu");
    assert_eq!(hpp["komponen"][0]["biaya"], 7_000);
    assert_eq!(hpp["komponen"][6]["jenis"], "BIAYA_PER_PORSI");

    let (_, daftar) = kirim(&app, "GET", "/api/resep", None).await;
    assert_eq!(daftar[0]["nama"], "Nastar");
    assert_eq!(daftar[0]["hpp_per_porsi"], 18_200);
    assert_eq!(daftar[0]["status"], "AMAN");
    assert_eq!(daftar[0]["galat"], Value::Null);

    let (_, detail) = kirim(&app, "GET", &format!("/api/resep/{resep_id}"), None).await;
    assert_eq!(detail["item"][1]["nama"], "Mentega");
    assert_eq!(detail["item"][1]["jumlah"], 250.0);
    assert_eq!(detail["biaya_lain"][1]["basis"], "PER_PORSI");

    // Draf: mentega 300 g → 14.700 + 4.500 = 19.200, tanpa mengubah data tersimpan
    let (status, draf) = kirim(
        &app,
        "POST",
        "/api/hitung/hpp-draf",
        Some(json!({ "resep_id": resep_id, "resep": resep_nastar(&ids, 300.0) })),
    )
    .await;
    assert_eq!(status, StatusCode::OK, "{draf}");
    assert_eq!(draf["hpp_per_porsi"], 19_200);
    let (_, hpp) = kirim(&app, "GET", &format!("/api/resep/{resep_id}/hpp"), None).await;
    assert_eq!(hpp["hpp_per_porsi"], 18_200);

    // Bahan yang dipakai resep tidak bisa dihapus
    let (status, e) = kirim(&app, "DELETE", &format!("/api/bahan/{}", ids[1]), None).await;
    assert_eq!(status, StatusCode::CONFLICT);
    assert_eq!(e["kode"], "MASIH_DIPAKAI");
    assert_eq!(e["pesan"], "Bahan ini masih dipakai di resep: Nastar");

    // Hapus resep, lalu bahannya bisa dihapus
    let (status, _) = kirim(&app, "DELETE", &format!("/api/resep/{resep_id}"), None).await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    let (status, _) = kirim(&app, "DELETE", &format!("/api/bahan/{}", ids[1]), None).await;
    assert_eq!(status, StatusCode::NO_CONTENT);
}

#[sqlx::test]
async fn bahan_crud_dan_riwayat(pool: MySqlPool) {
    let app = siapkan(pool).await;
    let id = tambah_bahan(&app, "Cabai", 40_000, 1.0, "kg").await;

    let (status, b) = kirim(
        &app,
        "PUT",
        &format!("/api/bahan/{id}"),
        Some(json!({
            "nama": "Cabai rawit", "kategori": "bumbu", "harga_beli": 55000,
            "jumlah_beli": 1, "satuan_beli": "kg", "susut_persen": 10
        })),
    )
    .await;
    assert_eq!(status, StatusCode::OK, "{b}");
    assert_eq!(b["nama"], "Cabai rawit");
    assert_eq!(b["kategori"], "Bumbu");
    assert_eq!(b["susut_persen"], 10.0);

    let (_, riwayat) = kirim(&app, "GET", &format!("/api/bahan/{id}/riwayat"), None).await;
    let harga: Vec<i64> = riwayat
        .as_array()
        .unwrap()
        .iter()
        .map(|r| r["harga_beli"].as_i64().unwrap())
        .collect();
    assert_eq!(harga, vec![55_000, 40_000]);

    let (_, semua) = kirim(&app, "GET", "/api/bahan", None).await;
    assert_eq!(semua.as_array().unwrap().len(), 1);
}

#[sqlx::test]
async fn format_error_konsisten(pool: MySqlPool) {
    let app = siapkan(pool).await;
    tambah_bahan(&app, "Gula", 15_000, 1.0, "kg").await;

    let (status, e) = kirim(&app, "POST", "/api/bahan", Some(json!({ "nama": "X" }))).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(e["kode"], "VALIDASI");

    let (status, e) = kirim(&app, "GET", "/api/bahan/abc", None).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(e["kode"], "VALIDASI");

    let (status, e) = kirim(&app, "GET", "/api/bahan/999", None).await;
    assert_eq!(status, StatusCode::NOT_FOUND);
    assert_eq!(e["pesan"], "Bahan tidak ditemukan");

    let (status, e) = kirim(
        &app,
        "POST",
        "/api/bahan",
        Some(json!({ "nama": "gula", "kategori": "Lainnya", "harga_beli": 1, "jumlah_beli": 1, "satuan_beli": "kg" })),
    )
    .await;
    assert_eq!(status, StatusCode::CONFLICT);
    assert_eq!(e["kode"], "NAMA_SUDAH_ADA");

    let (status, e) = kirim(
        &app,
        "POST",
        "/api/bahan",
        Some(json!({ "nama": "Garam", "kategori": "Bumbu", "harga_beli": 1, "jumlah_beli": 1, "satuan_beli": "toples" })),
    )
    .await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(e["kode"], "SATUAN_TIDAK_DIKENAL");

    let (status, e) = kirim(&app, "GET", "/api/tidak-ada", None).await;
    assert_eq!(status, StatusCode::NOT_FOUND);
    assert_eq!(e["kode"], "TIDAK_DITEMUKAN");
}

#[sqlx::test]
async fn pengaturan_channel_referensi(pool: MySqlPool) {
    let app = siapkan(pool).await;

    let (status, k) = kirim(&app, "GET", "/api/kesehatan", None).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(k["database"], "ok");

    let (_, r) = kirim(&app, "GET", "/api/referensi", None).await;
    assert_eq!(r["satuan"].as_array().unwrap().len(), 16);
    assert_eq!(r["kategori_resep"][2], "Kue");

    let (_, p) = kirim(&app, "GET", "/api/pengaturan", None).await;
    assert_eq!(p["target_margin_persen"], 40.0);
    assert_eq!(p["pembulatan"], 500);

    let (status, p) = kirim(
        &app,
        "PUT",
        "/api/pengaturan",
        Some(json!({
            "nama_usaha": "Kue Bu Ani", "target_margin_persen": 35,
            "pembulatan": 1000, "biaya_tetap_bulanan": 1500000, "onboarding_selesai": true
        })),
    )
    .await;
    assert_eq!(status, StatusCode::OK, "{p}");
    assert_eq!(p["nama_usaha"], "Kue Bu Ani");
    let (status, _) = kirim(
        &app,
        "PUT",
        "/api/pengaturan",
        Some(json!({
            "nama_usaha": "", "target_margin_persen": 40,
            "pembulatan": 250, "biaya_tetap_bulanan": 0, "onboarding_selesai": true
        })),
    )
    .await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);

    let (_, ch) = kirim(&app, "GET", "/api/channel", None).await;
    assert_eq!(ch.as_array().unwrap().len(), 4);
    assert_eq!(ch[0]["nama"], "Jual langsung");
    let id_langsung = ch[0]["id"].as_i64().unwrap();

    let (status, baru) = kirim(
        &app,
        "POST",
        "/api/channel",
        Some(json!({ "nama": "TikTok Shop", "komisi_persen": 8.5 })),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED);
    assert_eq!(baru["komisi_persen"], 8.5);

    let (status, e) = kirim(&app, "DELETE", &format!("/api/channel/{id_langsung}"), None).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(e["pesan"], "Channel Jual langsung tidak bisa dihapus");
}

#[sqlx::test]
async fn harga_jual_dan_harga_saran_per_channel(pool: MySqlPool) {
    let app = siapkan(pool).await;
    let (_, resep_id) = isi_nastar(&app).await;
    // GoFood komisi 20%
    let (_, channel) = kirim(&app, "GET", "/api/channel", None).await;
    let gofood = channel[1]["id"].as_i64().unwrap();
    let (status, _) = kirim(
        &app,
        "PUT",
        &format!("/api/channel/{gofood}"),
        Some(json!({ "nama": "GoFood", "komisi_persen": 20 })),
    )
    .await;
    assert_eq!(status, StatusCode::OK);

    let uri = format!("/api/resep/{resep_id}/harga");
    let (status, h) = kirim(&app, "GET", &uri, None).await;
    assert_eq!(status, StatusCode::OK, "{h}");
    assert_eq!(h["hpp_per_porsi"], 18_200);
    assert_eq!(h["harga_jual"], 30_500);
    assert_eq!(h["analisis"]["untung_per_porsi"], 12_300);
    assert_eq!(h["analisis"]["margin_aktual_persen"], 40.33);
    assert_eq!(h["analisis"]["food_cost_persen"], 59.67);
    assert_eq!(h["status"], "AMAN");
    assert_eq!(h["channel"][0]["nama"], "Jual langsung");
    assert_eq!(h["channel"][0]["harga_saran"], 30_500);
    assert_eq!(h["channel"][1]["harga_saran"], 45_500);
    // 45.500 − 18.200 − 9.100 komisi
    assert_eq!(h["channel"][1]["untung_per_porsi"], 18_200);

    // Pratinjau harga lain tanpa menyimpan
    let (_, p) = kirim(&app, "GET", &format!("{uri}?harga_jual=25000"), None).await;
    assert_eq!(p["harga_jual"], 25_000);
    assert_eq!(p["harga_jual_tersimpan"], 30_500);
    assert_eq!(p["status"], "TIPIS");
    let (_, p) = kirim(&app, "GET", &format!("{uri}?harga_jual=15000"), None).await;
    assert_eq!(p["status"], "RUGI");
    assert_eq!(p["analisis"]["untung_per_porsi"], -3_200);
    let (status, e) = kirim(&app, "GET", &format!("{uri}?harga_jual=0"), None).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(e["pesan"], "Harga jual harus lebih dari 0");
    let (status, e) = kirim(&app, "GET", &format!("{uri}?harga_jual=abc"), None).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(e["kode"], "VALIDASI");

    // Margin + komisi ≥ 100% → galat hanya di baris channel itu
    kirim(
        &app,
        "PUT",
        &format!("/api/channel/{gofood}"),
        Some(json!({ "nama": "GoFood", "komisi_persen": 60 })),
    )
    .await;
    let (_, h) = kirim(&app, "GET", &uri, None).await;
    assert_eq!(h["channel"][1]["harga_saran"], Value::Null);
    assert_eq!(
        h["channel"][1]["galat"],
        "Margin + komisi tidak boleh 100% atau lebih"
    );

    // Simpan harga jual saja
    let put = format!("/api/resep/{resep_id}/harga-jual");
    let (status, h) = kirim(&app, "PUT", &put, Some(json!({ "harga_jual": 25000 }))).await;
    assert_eq!(status, StatusCode::OK, "{h}");
    assert_eq!(h["harga_jual_tersimpan"], 25_000);
    let (_, daftar) = kirim(&app, "GET", "/api/resep", None).await;
    assert_eq!(daftar[0]["status"], "TIPIS");
    let (_, h) = kirim(&app, "PUT", &put, Some(json!({ "harga_jual": null }))).await;
    assert_eq!(h["status"], "BELUM_ADA_HARGA");
    assert_eq!(h["analisis"], Value::Null);
    let (status, _) = kirim(&app, "PUT", &put, Some(json!({ "harga_jual": -1 }))).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    let (status, _) = kirim(
        &app,
        "PUT",
        "/api/resep/999999/harga-jual",
        Some(json!({ "harga_jual": 1000 })),
    )
    .await;
    assert_eq!(status, StatusCode::NOT_FOUND);
}

#[sqlx::test]
async fn update_harga_massal_dan_dashboard(pool: MySqlPool) {
    let app = siapkan(pool).await;
    let (ids, resep_id) = isi_nastar(&app).await;

    let (status, d) = kirim(&app, "GET", "/api/dashboard", None).await;
    assert_eq!(status, StatusCode::OK, "{d}");
    assert_eq!(d["nama_usaha"], "Usaha uji");
    assert_eq!(d["jumlah_bahan"], 5);
    assert_eq!(d["jumlah_resep"], 1);
    assert_eq!(d["jumlah_aman"], 1);
    assert_eq!(d["jumlah_tipis"], 0);
    assert_eq!(d["perlu_perhatian"], json!([]));
    assert_eq!(d["bahan_naik"], json!([]));
    assert_eq!(d["target_margin_persen"], 40.0);
    assert_eq!(d["margin_rata_rata_persen"], 40.33);
    assert_eq!(d["contoh_margin"], json!([40.33]));

    // Tes simulasi 7.8, tapi sungguhan: mentega 80.000 → 100.000, telur tetap
    let (status, h) = kirim(
        &app,
        "POST",
        "/api/bahan/harga-massal",
        Some(json!({ "perubahan": [
            { "bahan_id": ids[1], "harga_beli": 100000 },
            { "bahan_id": ids[3], "harga_beli": 2000 }
        ] })),
    )
    .await;
    assert_eq!(status, StatusCode::OK, "{h}");
    assert_eq!(h["jumlah_diubah"], 1);
    assert_eq!(h["resep"][0]["resep_id"], resep_id);
    assert_eq!(h["resep"][0]["hpp_lama"], 18_200);
    assert_eq!(h["resep"][0]["hpp_baru"], 19_450);
    assert_eq!(h["resep"][0]["margin_baru"], 36.23);
    assert_eq!(h["resep"][0]["status_lama"], "AMAN");
    assert_eq!(h["resep"][0]["status_baru"], "TIPIS");

    let (_, d) = kirim(&app, "GET", "/api/dashboard", None).await;
    assert_eq!(d["jumlah_tipis"], 1);
    assert_eq!(d["perlu_perhatian"][0]["nama"], "Nastar");
    assert_eq!(d["bahan_naik"][0]["nama"], "Mentega");
    assert_eq!(d["bahan_naik"][0]["kategori"], "Lainnya");
    assert_eq!(d["perlu_perhatian"][0]["margin_aktual_persen"], 36.23);
    assert_eq!(d["perlu_perhatian"][0]["alasan"], "Mentega naik 25%");
    assert_eq!(d["margin_rata_rata_persen"], 36.23);
    assert_eq!(d["bahan_naik"][0]["harga_lama"], 80_000);
    assert_eq!(d["bahan_naik"][0]["harga_baru"], 100_000);
    assert_eq!(d["bahan_naik"][0]["persen_naik"], 25.0);
    assert_eq!(d["bahan_naik"].as_array().unwrap().len(), 1);

    // Gagal di tengah → tidak ada yang tersimpan
    let (status, e) = kirim(
        &app,
        "POST",
        "/api/bahan/harga-massal",
        Some(json!({ "perubahan": [
            { "bahan_id": ids[0], "harga_beli": 20000 },
            { "bahan_id": ids[2], "harga_beli": 0 }
        ] })),
    )
    .await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(e["pesan"], "Harga Gula halus harus lebih dari 0");
    let (_, b) = kirim(&app, "GET", &format!("/api/bahan/{}", ids[0]), None).await;
    assert_eq!(b["harga_beli"], 14_000);

    // Tanpa perubahan
    let (_, h) = kirim(
        &app,
        "POST",
        "/api/bahan/harga-massal",
        Some(json!({ "perubahan": [] })),
    )
    .await;
    assert_eq!(h["jumlah_diubah"], 0);
    assert_eq!(h["resep"], json!([]));
}

#[sqlx::test]
async fn bep_nastar_sesuai_contoh(pool: MySqlPool) {
    let app = siapkan(pool).await;
    let (_, resep_id) = isi_nastar(&app).await;
    let uri = format!("/api/resep/{resep_id}/bep");

    // Contoh 7.8: biaya tetap Rp1.500.000, harga jual Rp30.500, HPP Rp18.200
    let (status, b) = kirim(&app, "GET", &format!("{uri}?biaya_tetap=1500000"), None).await;
    assert_eq!(status, StatusCode::OK, "{b}");
    assert_eq!(b["status"], "BALIK_MODAL");
    assert_eq!(b["nama"], "Nastar");
    assert_eq!(b["hasil_satuan"], "toples");
    assert_eq!(b["hpp_per_porsi"], 18_200);
    assert_eq!(b["kontribusi_per_porsi"], 12_300);
    assert_eq!(b["porsi_per_bulan"], 122);
    assert_eq!(b["omzet_per_bulan"], 3_721_000);
    assert_eq!(b["hari_buka"], 26);
    assert_eq!(b["porsi_per_hari"], 5);

    // Tanpa parameter: biaya tetap dari pengaturan (default 0)
    let (_, b) = kirim(&app, "GET", &uri, None).await;
    assert_eq!(b["biaya_tetap_bulanan"], 0);
    assert_eq!(b["porsi_per_bulan"], 0);

    // Hari buka lain
    let (_, b) = kirim(
        &app,
        "GET",
        &format!("{uri}?biaya_tetap=1500000&hari_buka=30"),
        None,
    )
    .await;
    assert_eq!(b["porsi_per_hari"], 5); // 122 / 30 = 4,07 → 5

    // Harga jual di bawah HPP: tidak akan balik modal
    let (_, b) = kirim(
        &app,
        "GET",
        &format!("{uri}?biaya_tetap=1500000&harga_jual=18000"),
        None,
    )
    .await;
    assert_eq!(b["status"], "TIDAK_BALIK_MODAL");
    assert_eq!(b["kontribusi_per_porsi"], -200);
    assert_eq!(b["porsi_per_bulan"], Value::Null);

    // Isian salah
    let (status, e) = kirim(&app, "GET", &format!("{uri}?hari_buka=0"), None).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY, "{e}");
    let (status, _) = kirim(&app, "GET", &format!("{uri}?biaya_tetap=-5"), None).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);

    // Belum ada harga jual
    let (status, _) = kirim(
        &app,
        "PUT",
        &format!("/api/resep/{resep_id}/harga-jual"),
        Some(json!({ "harga_jual": null })),
    )
    .await;
    assert_eq!(status, StatusCode::OK);
    let (_, b) = kirim(&app, "GET", &format!("{uri}?biaya_tetap=1500000"), None).await;
    assert_eq!(b["status"], "BELUM_ADA_HARGA");
    assert_eq!(b["porsi_per_bulan"], Value::Null);

    let (status, _) = kirim(&app, "GET", "/api/resep/99999/bep", None).await;
    assert_eq!(status, StatusCode::NOT_FOUND);
}

#[sqlx::test]
async fn simulasi_tidak_mengubah_data(pool: MySqlPool) {
    let app = siapkan(pool).await;
    let (ids, resep_id) = isi_nastar(&app).await;

    // Tes simulasi 7.8: mentega naik 25%
    let uri = format!("/api/simulasi?bahan_id={}&persen=25", ids[1]);
    let (status, s) = kirim(&app, "GET", &uri, None).await;
    assert_eq!(status, StatusCode::OK, "{s}");
    assert_eq!(s["bahan"]["nama"], "Mentega");
    assert_eq!(s["persen"], 25.0);
    assert_eq!(s["harga_baru"], 100_000);
    assert_eq!(s["resep"][0]["resep_id"], resep_id);
    assert_eq!(s["resep"][0]["kategori"], "Kue");
    assert_eq!(s["resep"][0]["hpp_lama"], 18_200);
    assert_eq!(s["resep"][0]["hpp_baru"], 19_450);
    assert_eq!(s["resep"][0]["margin_lama"], 40.33);
    assert_eq!(s["resep"][0]["margin_baru"], 36.23);
    assert_eq!(s["resep"][0]["status_baru"], "TIPIS");

    // Data asli tetap
    let (_, b) = kirim(&app, "GET", &format!("/api/bahan/{}", ids[1]), None).await;
    assert_eq!(b["harga_beli"], 80_000);
    let (_, r) = kirim(&app, "GET", "/api/resep", None).await;
    assert_eq!(r[0]["hpp_per_porsi"], 18_200);
    assert_eq!(r[0]["status"], "AMAN");

    // Turun 10%
    let uri = format!("/api/simulasi?bahan_id={}&persen=-10", ids[1]);
    let (_, s) = kirim(&app, "GET", &uri, None).await;
    assert_eq!(s["harga_baru"], 72_000);
    assert_eq!(s["resep"][0]["hpp_baru"], 17_700);

    // Validasi
    let uri = format!("/api/simulasi?bahan_id={}&persen=-100", ids[1]);
    let (status, _) = kirim(&app, "GET", &uri, None).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    let (status, _) = kirim(&app, "GET", "/api/simulasi?bahan_id=99999&persen=10", None).await;
    assert_eq!(status, StatusCode::NOT_FOUND);
    let (status, _) = kirim(&app, "GET", "/api/simulasi?persen=10", None).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
}

#[sqlx::test]
async fn sub_resep_lewat_api(pool: MySqlPool) {
    let app = siapkan(pool).await;
    let nanas = tambah_bahan(&app, "Nanas", 20_000, 1.0, "kg").await;
    let gula = tambah_bahan(&app, "Gula pasir", 16_000, 1.0, "kg").await;

    // Selai buatan sendiri: hasil 500 g → bisa dipakai sebagai sub-resep
    let (status, selai) = kirim(
        &app,
        "POST",
        "/api/resep",
        Some(json!({
            "nama": "Selai nanas rumahan", "kategori": "Lainnya",
            "hasil_jumlah": 500, "hasil_satuan": "g",
            "item": [
                { "bahan_id": nanas, "jumlah": 1, "satuan": "kg" },
                { "bahan_id": gula, "jumlah": 250, "satuan": "g" }
            ],
            "biaya_lain": [ { "nama": "Gas", "nominal": 2000, "basis": "PER_BATCH" } ]
        })),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED, "{selai}");
    let selai_id = selai["id"].as_i64().unwrap();
    // HPP batch = 20.000 + 4.000 + 2.000 = 26.000 → Rp52 / g

    let (status, kue) = kirim(
        &app,
        "POST",
        "/api/resep",
        Some(json!({
            "nama": "Kue selai", "kategori": "Kue",
            "hasil_jumlah": 10, "hasil_satuan": "pcs", "harga_jual": 3000,
            "item": [ { "sub_resep_id": selai_id, "jumlah": 200, "satuan": "g" } ],
            "biaya_lain": []
        })),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED, "{kue}");
    let kue_id = kue["id"].as_i64().unwrap();
    let (_, h) = kirim(&app, "GET", &format!("/api/resep/{kue_id}/hpp"), None).await;
    assert_eq!(h["hpp_batch"], 10_400, "{h}");
    assert_eq!(h["hpp_per_porsi"], 1_040);

    // Simulasi bahan sub-resep ikut berdampak ke resep pemakainya
    let (_, s) = kirim(
        &app,
        "GET",
        &format!("/api/simulasi?bahan_id={nanas}&persen=50"),
        None,
    )
    .await;
    let nama: Vec<_> = s["resep"]
        .as_array()
        .unwrap()
        .iter()
        .map(|r| r["nama"].as_str().unwrap())
        .collect();
    assert_eq!(nama, ["Kue selai", "Selai nanas rumahan"]);
    // Selai: 36.000 / 500 g = Rp72/g → 200 g = 14.400 / 10 = 1.440
    assert_eq!(s["resep"][0]["hpp_baru"], 1_440);

    // Siklus ditolak: selai memakai kue selai
    let (status, e) = kirim(
        &app,
        "PUT",
        &format!("/api/resep/{selai_id}"),
        Some(json!({
            "nama": "Selai nanas rumahan", "kategori": "Lainnya",
            "hasil_jumlah": 500, "hasil_satuan": "g",
            "item": [
                { "bahan_id": nanas, "jumlah": 1, "satuan": "kg" },
                { "sub_resep_id": kue_id, "jumlah": 1, "satuan": "pcs" }
            ],
            "biaya_lain": []
        })),
    )
    .await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY, "{e}");
    assert_eq!(e["pesan"], "Resep tidak boleh saling memakai");
}

/// Ringkasan isi usaha yang tidak bergantung pada id: untuk membandingkan sebelum/sesudah pulih.
async fn potret(app: &Router) -> Value {
    let (_, resep) = kirim(app, "GET", "/api/resep", None).await;
    let (_, bahan) = kirim(app, "GET", "/api/bahan", None).await;
    let (_, pengaturan) = kirim(app, "GET", "/api/pengaturan", None).await;
    let (_, channel) = kirim(app, "GET", "/api/channel", None).await;
    let mut riwayat = Vec::new();
    for b in bahan.as_array().unwrap() {
        let id = b["id"].as_i64().unwrap();
        let (_, r) = kirim(app, "GET", &format!("/api/bahan/{id}/riwayat"), None).await;
        riwayat.push(json!([b["nama"], r.as_array().unwrap().len()]));
    }
    json!({
        "resep": resep.as_array().unwrap().iter()
            .map(|r| json!([r["nama"], r["hpp_per_porsi"], r["harga_jual"], r["status"]]))
            .collect::<Vec<_>>(),
        "bahan": bahan.as_array().unwrap().iter()
            .map(|b| json!([b["nama"], b["harga_beli"], b["jumlah_beli"], b["satuan_beli"]]))
            .collect::<Vec<_>>(),
        "riwayat": riwayat,
        "pengaturan": pengaturan,
        "channel": channel.as_array().unwrap().iter()
            .map(|c| json!([c["nama"], c["komisi_persen"], c["bawaan"]]))
            .collect::<Vec<_>>(),
    })
}

#[sqlx::test]
async fn cadangan_dan_pulihkan(pool: MySqlPool) {
    let app = siapkan(pool.clone()).await;
    let (ids, _) = isi_nastar(&app).await;
    // Sub-resep + perubahan harga (riwayat 2 baris) + pengaturan & komisi
    let (status, selai) = kirim(
        &app,
        "POST",
        "/api/resep",
        Some(json!({
            "nama": "Selai rumahan", "kategori": "Lainnya",
            "hasil_jumlah": 500, "hasil_satuan": "g",
            "item": [ { "bahan_id": ids[2], "jumlah": 250, "satuan": "g" } ],
            "biaya_lain": [ { "nama": "Gas", "nominal": 2000, "basis": "PER_BATCH" } ]
        })),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED, "{selai}");
    let (status, kue) = kirim(
        &app,
        "POST",
        "/api/resep",
        Some(json!({
            "nama": "Kue selai", "kategori": "Kue",
            "hasil_jumlah": 10, "hasil_satuan": "pcs", "harga_jual": 3000,
            "catatan": "Panggang 20 menit",
            "item": [ { "sub_resep_id": selai["id"], "jumlah": 200, "satuan": "g" } ],
            "biaya_lain": []
        })),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED, "{kue}");
    kirim(
        &app,
        "POST",
        "/api/bahan/harga-massal",
        Some(json!({ "perubahan": [ { "bahan_id": ids[1], "harga_beli": 100_000 } ] })),
    )
    .await;
    kirim(
        &app,
        "PUT",
        "/api/pengaturan",
        Some(json!({
            "nama_usaha": "Kue Bu Ani", "target_margin_persen": 45.0, "pembulatan": 1000,
            "biaya_tetap_bulanan": 1_500_000, "onboarding_selesai": true
        })),
    )
    .await;
    let (_, ch) = kirim(&app, "GET", "/api/channel", None).await;
    let gofood = ch[1]["id"].as_i64().unwrap();
    kirim(
        &app,
        "PUT",
        &format!("/api/channel/{gofood}"),
        Some(json!({ "nama": "GoFood", "komisi_persen": 20.0 })),
    )
    .await;
    let sebelum = potret(&app).await;

    let (status, berkas) = kirim(&app, "GET", "/api/cadangan", None).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(berkas["format"], "takar-cadangan");
    assert_eq!(berkas["versi"], 1);
    assert_eq!(berkas["bahan"].as_array().unwrap().len(), 5);
    assert_eq!(berkas["resep"].as_array().unwrap().len(), 3);

    // Pulihkan ke usaha lain yang masih kosong → isinya sama persis
    let usaha_baru = db::usaha::buat(&pool, "").await.unwrap();
    let app2 = router(StateApp {
        pool: pool.clone(),
        usaha_id: usaha_baru,
    });
    let (status, r) = kirim(&app2, "POST", "/api/cadangan", Some(berkas.clone())).await;
    assert_eq!(status, StatusCode::OK, "{r}");
    assert_eq!(r, json!({ "bahan": 5, "resep": 3, "channel": 4 }));
    assert_eq!(potret(&app2).await, sebelum);
    let (_, d) = kirim(&app2, "GET", "/api/resep", None).await;
    let kue2 = d
        .as_array()
        .unwrap()
        .iter()
        .find(|r| r["nama"] == "Kue selai")
        .unwrap();
    let (_, detail) = kirim(&app2, "GET", &format!("/api/resep/{}", kue2["id"]), None).await;
    assert_eq!(detail["catatan"], "Panggang 20 menit");

    // Pulihkan ke usaha yang sama (mengganti datanya) juga aman
    let (status, _) = kirim(&app, "POST", "/api/cadangan", Some(berkas.clone())).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(potret(&app).await, sebelum);

    // Berkas rusak ditolak dan data lama tetap utuh
    let mut rusak = berkas.clone();
    rusak["resep"][0]["item"][0]["bahan_id"] = json!(999_999);
    let (status, e) = kirim(&app, "POST", "/api/cadangan", Some(rusak)).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY, "{e}");
    assert!(e["pesan"].as_str().unwrap().contains("Nastar"), "{e}");

    let mut siklus = berkas.clone();
    let id_kue = siklus["resep"][2]["id"].clone();
    siklus["resep"][1]["item"] =
        json!([ { "sub_resep_id": id_kue, "jumlah": 1, "satuan": "pcs" } ]);
    let (status, e) = kirim(&app, "POST", "/api/cadangan", Some(siklus)).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY, "{e}");

    let mut asing = berkas.clone();
    asing["format"] = json!("lain");
    let (status, e) = kirim(&app, "POST", "/api/cadangan", Some(asing)).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(e["pesan"], "Berkas ini bukan cadangan Takar");

    let (status, _) = kirim(&app, "POST", "/api/cadangan", Some(json!({ "isi": 1 }))).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);

    assert_eq!(potret(&app).await, sebelum);
}
