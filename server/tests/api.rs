//! Test REST API dari ujung ke ujung: HTTP → handler → MySQL → JSON.
//! Setiap test mendapat database MySQL sementara sendiri (#[sqlx::test]).

use axum::body::Body;
use axum::http::{Request, StatusCode};
use axum::Router;
use http_body_util::BodyExt;
use serde_json::{json, Value};
use sqlx::MySqlPool;
use tower::ServiceExt;

use takar_server::api::{router, Konfigurasi, StateApp};

/// Router + token login milik satu akun uji.
#[derive(Clone)]
struct Uji {
    app: Router,
    token: Option<String>,
}

impl Uji {
    /// Sudut pandang orang yang belum masuk (tanpa token).
    fn tamu(&self) -> Uji {
        Uji { app: self.app.clone(), token: None }
    }

    fn dengan_token(&self, token: &str) -> Uji {
        Uji { app: self.app.clone(), token: Some(token.to_string()) }
    }
}

fn router_uji(pool: MySqlPool) -> Router {
    router(StateApp::new(pool, Konfigurasi::default()))
}

/// Daftarkan akun baru lewat API dan kembalikan klien yang sudah masuk.
async fn akun_baru(app: &Uji, email: &str) -> Uji {
    let (status, b) = kirim(
        &app.tamu(),
        "POST",
        "/api/akun/daftar",
        Some(json!({ "email": email, "sandi": "rahasia123", "nama_usaha": "Usaha uji" })),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED, "{b}");
    app.dengan_token(b["token"].as_str().unwrap())
}

async fn siapkan(pool: MySqlPool) -> Uji {
    let app = Uji { app: router_uji(pool), token: None };
    akun_baru(&app, "uji@takar.id").await
}

async fn kirim(app: &Uji, metode: &str, uri: &str, body: Option<Value>) -> (StatusCode, Value) {
    let mut req = Request::builder().method(metode).uri(uri);
    if let Some(t) = &app.token {
        req = req.header("authorization", format!("Bearer {t}"));
    }
    let body = match body {
        Some(v) => {
            req = req.header("content-type", "application/json");
            Body::from(v.to_string())
        }
        None => Body::empty(),
    };
    let res = app.app.clone().oneshot(req.body(body).unwrap()).await.unwrap();
    let status = res.status();
    let bytes = res.into_body().collect().await.unwrap().to_bytes();
    let json = if bytes.is_empty() {
        Value::Null
    } else {
        serde_json::from_slice(&bytes).unwrap()
    };
    (status, json)
}

async fn tambah_bahan(app: &Uji, nama: &str, harga: i64, jumlah: f64, satuan: &str) -> i64 {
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

async fn isi_nastar(app: &Uji) -> ([i64; 5], i64) {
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
    // Harga jual 30.500: margin (30.500 - 19.200) / 30.500 = 37,05% < target 40% -> tipis
    assert_eq!(draf["margin_aktual_persen"], 37.05);
    assert_eq!(draf["status"], "TIPIS");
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

    // Pratinjau: dampaknya dihitung, tapi tidak ada yang tersimpan
    let (status, p) = kirim(
        &app,
        "POST",
        "/api/bahan/harga-massal",
        Some(json!({ "pratinjau": true, "perubahan": [
            { "bahan_id": ids[1], "harga_beli": 100000 }
        ] })),
    )
    .await;
    assert_eq!(status, StatusCode::OK, "{p}");
    assert_eq!(p["resep"][0]["hpp_baru"], 19_450);
    let (_, d) = kirim(&app, "GET", "/api/dashboard", None).await;
    assert_eq!(d["jumlah_tipis"], 0);
    assert_eq!(d["bahan_naik"], json!([]));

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
async fn potret(app: &Uji) -> Value {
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
    let app2 = akun_baru(&app, "kedua@takar.id").await;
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

// ---------------------------------------------------------------------------
// Fase 7: akun, keamanan, paket gratis/Pro, langganan
// ---------------------------------------------------------------------------

async fn kirim_mentah(app: &Uji, metode: &str, uri: &str) -> (StatusCode, axum::http::HeaderMap, Vec<u8>) {
    let mut req = Request::builder().method(metode).uri(uri);
    if let Some(t) = &app.token {
        req = req.header("authorization", format!("Bearer {t}"));
    }
    let res = app.app.clone().oneshot(req.body(Body::empty()).unwrap()).await.unwrap();
    let status = res.status();
    let headers = res.headers().clone();
    let bytes = res.into_body().collect().await.unwrap().to_bytes().to_vec();
    (status, headers, bytes)
}

async fn masuk(app: &Uji, email: &str, sandi: &str) -> (StatusCode, Value) {
    kirim(
        &app.tamu(),
        "POST",
        "/api/akun/masuk",
        Some(json!({ "email": email, "sandi": sandi })),
    )
    .await
}

fn resep_sederhana(nama: &str, bahan_id: i64) -> Value {
    json!({
        "nama": nama, "kategori": "Kue", "hasil_jumlah": 10, "hasil_satuan": "pcs",
        "item": [ { "bahan_id": bahan_id, "jumlah": 100, "satuan": "g" } ],
        "biaya_lain": []
    })
}

#[sqlx::test]
async fn tanpa_login_ditolak(pool: MySqlPool) {
    let app = siapkan(pool).await;
    let tamu = app.tamu();
    for (m, uri) in [
        ("GET", "/api/bahan"),
        ("GET", "/api/resep"),
        ("GET", "/api/dashboard"),
        ("GET", "/api/pengaturan"),
        ("GET", "/api/cadangan"),
        ("GET", "/api/akun"),
        ("POST", "/api/akun/keluar"),
        ("GET", "/api/resep/1/pdf"),
    ] {
        let (status, e) = kirim(&tamu, m, uri, None).await;
        assert_eq!(status, StatusCode::UNAUTHORIZED, "{m} {uri}");
        assert_eq!(e["kode"], "BELUM_MASUK");
    }
    // Token palsu / rusak juga ditolak
    for t in ["x", "Bearer", &"A".repeat(43), "' OR 1=1 --"] {
        let (status, _) = kirim(&app.dengan_token(t), "GET", "/api/bahan", None).await;
        assert_eq!(status, StatusCode::UNAUTHORIZED, "{t}");
    }
    // Yang publik: cek kesehatan & referensi satuan
    assert_eq!(kirim(&tamu, "GET", "/api/kesehatan", None).await.0, StatusCode::OK);
    assert_eq!(kirim(&tamu, "GET", "/api/referensi", None).await.0, StatusCode::OK);
}

#[sqlx::test]
async fn daftar_masuk_keluar(pool: MySqlPool) {
    let app = siapkan(pool).await;
    let (status, a) = kirim(&app, "GET", "/api/akun", None).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(a["email"], "uji@takar.id");
    assert_eq!(a["pro"], false);
    assert_eq!(a["batas_resep"], 5);
    assert_eq!(a["id_tagihan"].as_str().unwrap().len(), 32);
    assert!(a.get("hash_sandi").is_none());

    // Email sama (beda huruf besar/kecil & spasi) ditolak
    let (status, e) = kirim(
        &app.tamu(),
        "POST",
        "/api/akun/daftar",
        Some(json!({ "email": "  UJI@Takar.ID ", "sandi": "rahasia123" })),
    )
    .await;
    assert_eq!(status, StatusCode::CONFLICT, "{e}");
    assert_eq!(e["kode"], "EMAIL_SUDAH_TERDAFTAR");
    // Sandi lemah & email aneh ditolak
    for body in [
        json!({ "email": "baru@takar.id", "sandi": "1234567" }),
        json!({ "email": "bukan-email", "sandi": "rahasia123" }),
    ] {
        let (status, _) = kirim(&app.tamu(), "POST", "/api/akun/daftar", Some(body)).await;
        assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    }

    // Sandi salah & email tak terdaftar: pesan sama persis (tidak membocorkan email)
    let (s1, e1) = masuk(&app, "uji@takar.id", "salah-sandi").await;
    let (s2, e2) = masuk(&app, "tidak-ada@takar.id", "salah-sandi").await;
    assert_eq!(s1, StatusCode::UNAUTHORIZED);
    assert_eq!((s1, &e1), (s2, &e2));

    let (status, m) = masuk(&app, "Uji@Takar.id", "rahasia123").await;
    assert_eq!(status, StatusCode::OK, "{m}");
    let hp2 = app.dengan_token(m["token"].as_str().unwrap());
    assert_eq!(kirim(&hp2, "GET", "/api/bahan", None).await.0, StatusCode::OK);

    // Keluar: token HP2 mati, HP1 tetap jalan
    assert_eq!(kirim(&hp2, "POST", "/api/akun/keluar", None).await.0, StatusCode::NO_CONTENT);
    assert_eq!(kirim(&hp2, "GET", "/api/bahan", None).await.0, StatusCode::UNAUTHORIZED);
    assert_eq!(kirim(&app, "GET", "/api/bahan", None).await.0, StatusCode::OK);
}

#[sqlx::test]
async fn data_antar_akun_terpisah(pool: MySqlPool) {
    let a = siapkan(pool.clone()).await;
    let b = akun_baru(&a, "budi@takar.id").await;
    let (ids, nastar) = isi_nastar(&a).await;
    takar_server::db::akun::beri_pro(&pool, "budi@takar.id", 30).await.unwrap();

    // B tidak melihat & tidak bisa menyentuh data A
    assert_eq!(kirim(&b, "GET", "/api/bahan", None).await.1, json!([]));
    assert_eq!(kirim(&b, "GET", "/api/resep", None).await.1, json!([]));
    let bahan_a = ids[0];
    for (m, uri, body) in [
        ("GET", format!("/api/bahan/{bahan_a}"), None),
        ("GET", format!("/api/bahan/{bahan_a}/riwayat"), None),
        (
            "PUT",
            format!("/api/bahan/{bahan_a}"),
            Some(json!({ "nama": "Curian", "kategori": "Lainnya", "harga_beli": 1, "jumlah_beli": 1, "satuan_beli": "kg" })),
        ),
        ("DELETE", format!("/api/bahan/{bahan_a}"), None),
        ("GET", format!("/api/resep/{nastar}"), None),
        ("GET", format!("/api/resep/{nastar}/hpp"), None),
        ("GET", format!("/api/resep/{nastar}/harga"), None),
        ("GET", format!("/api/resep/{nastar}/bep"), None),
        ("GET", format!("/api/resep/{nastar}/pdf"), None),
        ("PUT", format!("/api/resep/{nastar}/harga-jual"), Some(json!({ "harga_jual": 1 }))),
        ("PUT", format!("/api/resep/{nastar}"), Some(resep_sederhana("Curian", bahan_a))),
        ("DELETE", format!("/api/resep/{nastar}"), None),
    ] {
        let (status, e) = kirim(&b, m, &uri, body).await;
        assert_eq!(status, StatusCode::NOT_FOUND, "{m} {uri}: {e}");
    }
    // Memakai bahan / sub-resep milik A di resep B juga ditolak
    let (status, _) = kirim(&b, "POST", "/api/resep", Some(resep_sederhana("Curian", bahan_a))).await;
    assert_ne!(status, StatusCode::CREATED);
    let (status, _) = kirim(
        &b,
        "POST",
        "/api/hitung/hpp-draf",
        Some(json!({
            "nama": "x", "kategori": "Kue", "hasil_jumlah": 1, "hasil_satuan": "pcs",
            "item": [ { "sub_resep_id": nastar, "jumlah": 1, "satuan": "toples" } ], "biaya_lain": []
        })),
    )
    .await;
    assert_ne!(status, StatusCode::OK);
    // Harga massal untuk bahan A dari akun B tidak mengubah apa pun
    let (status, _) = kirim(
        &b,
        "POST",
        "/api/bahan/harga-massal",
        Some(json!({ "perubahan": [ { "bahan_id": bahan_a, "harga_beli": 1 } ] })),
    )
    .await;
    assert_ne!(status, StatusCode::OK);

    // Data A masih utuh
    let (_, bahan) = kirim(&a, "GET", &format!("/api/bahan/{bahan_a}"), None).await;
    assert_eq!(bahan["nama"], "Tepung terigu");
    assert_eq!(bahan["harga_beli"], 14_000);
    assert_eq!(kirim(&a, "GET", "/api/resep", None).await.1.as_array().unwrap().len(), 1);
}

#[sqlx::test]
async fn batas_paket_gratis_dan_pro(pool: MySqlPool) {
    let app = siapkan(pool.clone()).await;
    let tepung = tambah_bahan(&app, "Tepung", 14_000, 1.0, "kg").await;
    for i in 1..=5 {
        let (status, r) = kirim(&app, "POST", "/api/resep", Some(resep_sederhana(&format!("Kue {i}"), tepung))).await;
        assert_eq!(status, StatusCode::CREATED, "{r}");
    }
    let (status, e) = kirim(&app, "POST", "/api/resep", Some(resep_sederhana("Kue 6", tepung))).await;
    assert_eq!(status, StatusCode::PAYMENT_REQUIRED, "{e}");
    assert_eq!(e["kode"], "KHUSUS_PRO");
    // Mengubah resep yang sudah ada tetap boleh
    let (_, daftar) = kirim(&app, "GET", "/api/resep", None).await;
    let id = daftar[0]["id"].as_i64().unwrap();
    let (status, _) = kirim(&app, "PUT", &format!("/api/resep/{id}"), Some(resep_sederhana("Kue ubah", tepung))).await;
    assert_eq!(status, StatusCode::OK);

    // PDF khusus Pro
    let (status, _, _) = kirim_mentah(&app, "GET", &format!("/api/resep/{id}/pdf")).await;
    assert_eq!(status, StatusCode::PAYMENT_REQUIRED);

    // Pulihkan cadangan berisi 6 resep ditolak untuk akun gratis
    let (_, mut berkas) = kirim(&app, "GET", "/api/cadangan", None).await;
    let mut tambahan = berkas["resep"][0].clone();
    tambahan["id"] = json!(999);
    tambahan["nama"] = json!("Kue 6");
    berkas["resep"].as_array_mut().unwrap().push(tambahan);
    let (status, e) = kirim(&app, "POST", "/api/cadangan", Some(berkas.clone())).await;
    assert_eq!(status, StatusCode::PAYMENT_REQUIRED, "{e}");

    // Jadi Pro (lewat perintah admin): batas hilang
    takar_server::db::akun::beri_pro(&pool, "uji@takar.id", 30).await.unwrap();
    let (_, a) = kirim(&app, "GET", "/api/akun", None).await;
    assert_eq!(a["pro"], true);
    assert_eq!(a["batas_resep"], Value::Null);
    assert!(a["pro_sampai"].as_str().unwrap().ends_with('Z'));
    let (status, _) = kirim(&app, "POST", "/api/resep", Some(resep_sederhana("Kue 6", tepung))).await;
    assert_eq!(status, StatusCode::CREATED);
    let (status, headers, isi) = kirim_mentah(&app, "GET", &format!("/api/resep/{id}/pdf")).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(headers["content-type"], "application/pdf");
    assert_eq!(headers["content-disposition"], "attachment; filename=\"takar-kue-ubah.pdf\"");
    assert_eq!(headers["x-content-type-options"], "nosniff");
    assert_eq!(headers["cache-control"], "no-store");
    assert!(isi.starts_with(b"%PDF-1.4"));
    assert!(String::from_utf8_lossy(&isi).contains("(Kue ubah)"));
    let (status, _) = kirim(&app, "POST", "/api/cadangan", Some(berkas)).await;
    assert_eq!(status, StatusCode::OK);

    // Pro dicabut: tambah resep ditolak lagi, data tetap ada
    takar_server::db::akun::beri_pro(&pool, "uji@takar.id", 0).await.unwrap();
    let (status, _) = kirim(&app, "POST", "/api/resep", Some(resep_sederhana("Kue 7", tepung))).await;
    assert_eq!(status, StatusCode::PAYMENT_REQUIRED);
    assert_eq!(kirim(&app, "GET", "/api/resep", None).await.1.as_array().unwrap().len(), 6);
}

#[sqlx::test]
async fn riwayat_harga_gratis_dibatasi(pool: MySqlPool) {
    let app = siapkan(pool.clone()).await;
    let id = tambah_bahan(&app, "Mentega", 80_000, 1.0, "kg").await;
    for harga in [82_000, 85_000] {
        kirim(
            &app,
            "PUT",
            &format!("/api/bahan/{id}"),
            Some(json!({ "nama": "Mentega", "kategori": "Lainnya", "harga_beli": harga, "jumlah_beli": 1, "satuan_beli": "kg" })),
        )
        .await;
    }
    // Mundurkan dua catatan pertama jadi 40 & 60 hari lalu
    sqlx::query(
        "UPDATE riwayat_harga SET tanggal = UTC_TIMESTAMP() - INTERVAL 60 DAY WHERE bahan_id = ? AND harga_beli = 80000",
    )
    .bind(id)
    .execute(&pool)
    .await
    .unwrap();
    sqlx::query(
        "UPDATE riwayat_harga SET tanggal = UTC_TIMESTAMP() - INTERVAL 40 DAY WHERE bahan_id = ? AND harga_beli = 82000",
    )
    .bind(id)
    .execute(&pool)
    .await
    .unwrap();
    let (_, r) = kirim(&app, "GET", &format!("/api/bahan/{id}/riwayat"), None).await;
    assert_eq!(r.as_array().unwrap().len(), 1, "{r}");
    assert_eq!(r[0]["harga_beli"], 85_000);

    takar_server::db::akun::beri_pro(&pool, "uji@takar.id", 30).await.unwrap();
    let (_, r) = kirim(&app, "GET", &format!("/api/bahan/{id}/riwayat"), None).await;
    assert_eq!(r.as_array().unwrap().len(), 3);
}

#[sqlx::test]
async fn ganti_sandi_dan_hapus_akun(pool: MySqlPool) {
    let hp1 = siapkan(pool.clone()).await;
    let lain = akun_baru(&hp1, "lain@takar.id").await;
    tambah_bahan(&lain, "Gula", 15_000, 1.0, "kg").await;
    let (_, m) = masuk(&hp1, "uji@takar.id", "rahasia123").await;
    let hp2 = hp1.dengan_token(m["token"].as_str().unwrap());

    let (status, _) = kirim(
        &hp1,
        "PUT",
        "/api/akun/sandi",
        Some(json!({ "sandi_lama": "salah-sekali", "sandi_baru": "sandiBaru99" })),
    )
    .await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);
    let (status, _) = kirim(
        &hp1,
        "PUT",
        "/api/akun/sandi",
        Some(json!({ "sandi_lama": "rahasia123", "sandi_baru": "sandiBaru99" })),
    )
    .await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    // HP lain otomatis keluar, HP ini tetap masuk
    assert_eq!(kirim(&hp2, "GET", "/api/bahan", None).await.0, StatusCode::UNAUTHORIZED);
    assert_eq!(kirim(&hp1, "GET", "/api/bahan", None).await.0, StatusCode::OK);
    assert_eq!(masuk(&hp1, "uji@takar.id", "rahasia123").await.0, StatusCode::UNAUTHORIZED);
    assert_eq!(masuk(&hp1, "uji@takar.id", "sandiBaru99").await.0, StatusCode::OK);

    // Hapus akun wajib sandi yang benar
    tambah_bahan(&hp1, "Tepung", 14_000, 1.0, "kg").await;
    let (status, _) = kirim(&hp1, "POST", "/api/akun/hapus", Some(json!({ "sandi": "rahasia123" }))).await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);
    assert_eq!(kirim(&hp1, "GET", "/api/bahan", None).await.1.as_array().unwrap().len(), 1);
    let (status, _) = kirim(&hp1, "POST", "/api/akun/hapus", Some(json!({ "sandi": "sandiBaru99" }))).await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    assert_eq!(kirim(&hp1, "GET", "/api/bahan", None).await.0, StatusCode::UNAUTHORIZED);
    assert_eq!(masuk(&hp1, "uji@takar.id", "sandiBaru99").await.0, StatusCode::UNAUTHORIZED);
    let sisa: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM bahan").fetch_one(&pool).await.unwrap();
    assert_eq!(sisa, 1, "hanya data akun lain yang tersisa");
    assert_eq!(kirim(&lain, "GET", "/api/bahan", None).await.1.as_array().unwrap().len(), 1);
    // Email boleh dipakai daftar lagi
    akun_baru(&hp1, "uji@takar.id").await;
}

#[sqlx::test]
async fn tebak_sandi_dibatasi(pool: MySqlPool) {
    let app = siapkan(pool).await;
    for _ in 0..10 {
        assert_eq!(masuk(&app, "uji@takar.id", "tebakan-salah").await.0, StatusCode::UNAUTHORIZED);
    }
    // Setelah 10 gagal, sandi benar pun ditolak sementara
    let (status, e) = masuk(&app, "uji@takar.id", "rahasia123").await;
    assert_eq!(status, StatusCode::TOO_MANY_REQUESTS, "{e}");
    assert_eq!(e["kode"], "TERLALU_BANYAK");
}

#[sqlx::test]
async fn body_terlalu_besar_ditolak(pool: MySqlPool) {
    let app = siapkan(pool).await;
    let besar = "x".repeat(2 * 1024 * 1024);
    let (status, _) = kirim(
        &app,
        "POST",
        "/api/bahan",
        Some(json!({ "nama": besar, "kategori": "Lainnya", "harga_beli": 1, "jumlah_beli": 1, "satuan_beli": "kg" })),
    )
    .await;
    assert_eq!(status, StatusCode::PAYLOAD_TOO_LARGE);
}

mod play_palsu {
    use std::collections::HashMap;
    use std::sync::Mutex;

    use takar_server::domain::langganan::LanggananPlay;
    use takar_server::error::{KodeError, TakarError};
    use takar_server::play::{MasaDepan, PemeriksaPlay};

    /// Google Play tiruan: token → data langganan.
    #[derive(Default)]
    pub struct PlayPalsu {
        pub data: Mutex<HashMap<String, LanggananPlay>>,
        pub diakui: Mutex<Vec<String>>,
        pub batal: Mutex<Vec<(String, i64)>>,
    }

    impl PemeriksaPlay for PlayPalsu {
        fn periksa<'a>(&'a self, token: &'a str) -> MasaDepan<'a, LanggananPlay> {
            Box::pin(async move {
                self.data.lock().unwrap().get(token).cloned().ok_or_else(|| {
                    TakarError::new(KodeError::PembelianTidakSah, "Pembelian tidak ditemukan")
                })
            })
        }
        fn akui<'a>(&'a self, _produk: &'a str, token: &'a str) -> MasaDepan<'a, ()> {
            Box::pin(async move {
                self.diakui.lock().unwrap().push(token.to_string());
                Ok(())
            })
        }
        fn dibatalkan(&self) -> MasaDepan<'_, Vec<(String, i64)>> {
            Box::pin(async move { Ok(self.batal.lock().unwrap().clone()) })
        }
    }
}

#[sqlx::test]
async fn langganan_google_play(pool: MySqlPool) {
    use std::sync::Arc;
    use takar_server::domain::langganan::LanggananPlay;

    // Tanpa konfigurasi pembayaran → 503
    let tanpa = siapkan(pool.clone()).await;
    let (status, _) = kirim(
        &tanpa,
        "POST",
        "/api/langganan/google",
        Some(json!({ "produk_id": "takar_pro", "token_pembelian": "abc" })),
    )
    .await;
    assert_eq!(status, StatusCode::SERVICE_UNAVAILABLE);

    let palsu = Arc::new(play_palsu::PlayPalsu::default());
    let mut state = StateApp::new(
        pool.clone(),
        Konfigurasi { produk_pro: vec!["takar_pro".into()], ..Default::default() },
    );
    state.play = Some(palsu.clone());
    let state_uji = state.clone();
    let dasar = Uji { app: router(state), token: None };
    let ani = akun_baru(&dasar, "ani@takar.id").await;
    let budi = akun_baru(&dasar, "budi@takar.id").await;
    let id_ani = kirim(&ani, "GET", "/api/akun", None).await.1["id_tagihan"].as_str().unwrap().to_string();
    let id_budi = kirim(&budi, "GET", "/api/akun", None).await.1["id_tagihan"].as_str().unwrap().to_string();
    assert_ne!(id_ani, id_budi);

    let langganan = |id: &str, status: &str, sampai: &str| LanggananPlay {
        status: status.into(),
        perlu_diakui: true,
        id_akun: Some(id.into()),
        item: vec![("takar_pro".into(), Some(sampai.into()))],
    };
    {
        let mut d = palsu.data.lock().unwrap();
        d.insert("token-ani".into(), langganan(&id_ani, "SUBSCRIPTION_STATE_ACTIVE", "2099-01-01T00:00:00Z"));
        d.insert("token-habis".into(), langganan(&id_ani, "SUBSCRIPTION_STATE_EXPIRED", "2020-01-01T00:00:00Z"));
    }
    let beli = |token: &str, produk: &str| json!({ "produk_id": produk, "token_pembelian": token });

    // Produk lain / token aneh / tidak dikenal ditolak
    for body in [beli("token-ani", "produk_lain"), beli("../../x", "takar_pro"), beli("tidak-ada", "takar_pro"), beli("token-habis", "takar_pro")] {
        let (status, e) = kirim(&ani, "POST", "/api/langganan/google", Some(body.clone())).await;
        assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY, "{body} {e}");
    }
    // Budi memakai token milik Ani → ditolak, Budi tetap gratis
    let (status, e) = kirim(&budi, "POST", "/api/langganan/google", Some(beli("token-ani", "takar_pro"))).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY, "{e}");
    assert_eq!(kirim(&budi, "GET", "/api/akun", None).await.1["pro"], false);

    // Ani memakai tokennya sendiri → Pro sampai tanggal dari Google, dan di-acknowledge
    let (status, a) = kirim(&ani, "POST", "/api/langganan/google", Some(beli("token-ani", "takar_pro"))).await;
    assert_eq!(status, StatusCode::OK, "{a}");
    assert_eq!(a["pro"], true);
    assert_eq!(a["pro_sampai"], "2099-01-01T00:00:00Z");
    assert_eq!(palsu.diakui.lock().unwrap().as_slice(), ["token-ani"]);
    // Mengirim ulang token yang sama tidak masalah (idempoten)
    let (status, _) = kirim(&ani, "POST", "/api/langganan/google", Some(beli("token-ani", "takar_pro"))).await;
    assert_eq!(status, StatusCode::OK);
    let jumlah: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM langganan").fetch_one(&pool).await.unwrap();
    assert_eq!(jumlah, 1);

    // Refund di Google Play: muncul di daftar pembatalan dan statusnya jadi EXPIRED.
    // Pemantau pembatalan memeriksa ulang ke Google lalu mencabut Pro.
    sqlx::query("UPDATE langganan SET diperbarui_pada = UTC_TIMESTAMP() - INTERVAL 1 HOUR")
        .execute(&pool)
        .await
        .unwrap();
    let sekarang_ms = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_millis() as i64;
    palsu.data.lock().unwrap().insert(
        "token-ani".into(),
        langganan(&id_ani, "SUBSCRIPTION_STATE_EXPIRED", "2020-01-01T00:00:00Z"),
    );
    palsu.batal.lock().unwrap().push(("token-ani".into(), sekarang_ms - 60_000));
    // Token yang tidak kita kenal diabaikan.
    palsu.batal.lock().unwrap().push(("token-asing".into(), sekarang_ms));
    let n = takar_server::api::langganan::proses_pembatalan(&state_uji).await.unwrap();
    assert_eq!(n, 1);
    let a = kirim(&ani, "GET", "/api/akun", None).await.1;
    assert_eq!(a["pro"], false, "{a}");
    assert_eq!(a["pro_sampai"], serde_json::Value::Null, "{a}");
    let status: String = sqlx::query_scalar("SELECT status FROM langganan").fetch_one(&pool).await.unwrap();
    assert_eq!(status, "SUBSCRIPTION_STATE_EXPIRED");
    // Sudah diperiksa setelah waktu pembatalan → tidak diperiksa lagi.
    assert_eq!(takar_server::api::langganan::proses_pembatalan(&state_uji).await.unwrap(), 0);

    // Pro manual dari admin tidak ikut hilang karena langganan Play dicabut, dan sebaliknya
    // mencabut Pro manual tidak menghapus langganan Play yang masih aktif.
    takar_server::db::akun::beri_pro(&pool, "ani@takar.id", 30).await.unwrap();
    assert_eq!(kirim(&ani, "GET", "/api/akun", None).await.1["pro"], true);
    palsu.data.lock().unwrap().insert(
        "token-ani".into(),
        langganan(&id_ani, "SUBSCRIPTION_STATE_ACTIVE", "2099-01-01T00:00:00Z"),
    );
    let (status, a) = kirim(&ani, "POST", "/api/langganan/google", Some(beli("token-ani", "takar_pro"))).await;
    assert_eq!(status, StatusCode::OK, "{a}");
    assert_eq!(a["pro_sampai"], "2099-01-01T00:00:00Z");
    takar_server::db::akun::beri_pro(&pool, "ani@takar.id", 0).await.unwrap();
    let a = kirim(&ani, "GET", "/api/akun", None).await.1;
    assert_eq!(a["pro_sampai"], "2099-01-01T00:00:00Z", "{a}");
}

#[sqlx::test]
async fn data_contoh_lengkap_dan_bisa_diulang(pool: MySqlPool) {
    let app = siapkan(pool.clone()).await;
    isi_nastar(&app).await;
    // Nastar + 5 resep contoh melewati batas gratis, jadi akun uji dibuat Pro dulu.
    takar_server::db::akun::beri_pro(&pool, "uji@takar.id", 30)
        .await
        .unwrap();
    let usaha = takar_server::db::akun::cari_email(&pool, "uji@takar.id")
        .await
        .unwrap()
        .unwrap()
        .usaha_id;

    let r = takar_server::contoh::isi(&pool, usaha).await.unwrap();
    assert_eq!((r.bahan, r.resep, r.biaya_tetap_diisi), (16, 5, true));

    let (_, daftar) = kirim(&app, "GET", "/api/resep", None).await;
    let status: std::collections::BTreeMap<String, String> = daftar
        .as_array()
        .unwrap()
        .iter()
        .map(|r| {
            (
                r["nama"].as_str().unwrap().to_string(),
                r["status"].as_str().unwrap().to_string(),
            )
        })
        .collect();
    assert_eq!(status["Es kopi susu gula aren"], "AMAN");
    assert_eq!(status["Kastengel"], "AMAN");
    assert_eq!(status["Nasi ayam geprek"], "TIPIS");
    assert_eq!(status["Brownies cokelat"], "RUGI");
    assert_eq!(status["Sambal bawang"], "BELUM_ADA_HARGA");

    let (_, d) = kirim(&app, "GET", "/api/dashboard", None).await;
    assert_eq!(d["jumlah_bahan"], 21);
    assert_eq!(d["jumlah_resep"], 6);
    let naik: Vec<&str> = d["bahan_naik"]
        .as_array()
        .unwrap()
        .iter()
        .map(|b| b["nama"].as_str().unwrap())
        .collect();
    assert_eq!(naik[0], "Cabai merah keriting");
    assert!(naik.contains(&"Kopi bubuk robusta"), "{naik:?}");

    // Dijalankan ulang: tidak ada yang dobel, pengaturan tidak ditimpa lagi.
    let r = takar_server::contoh::isi(&pool, usaha).await.unwrap();
    assert_eq!((r.bahan, r.resep, r.biaya_tetap_diisi), (0, 0, false));
}

mod email_palsu {
    use std::sync::Mutex;

    use takar_server::email::{Email, PengirimEmail};
    use takar_server::play::MasaDepan;

    /// Kotak keluar tiruan: email disimpan di memori.
    #[derive(Default)]
    pub struct EmailPalsu {
        pub terkirim: Mutex<Vec<Email>>,
    }

    impl PengirimEmail for EmailPalsu {
        fn kirim<'a>(&'a self, email: &'a Email) -> MasaDepan<'a, ()> {
            Box::pin(async move {
                self.terkirim.lock().unwrap().push(email.clone());
                Ok(())
            })
        }
    }
}

/// Router dengan kotak keluar tiruan + akun `uji@takar.id` yang sudah masuk.
async fn siapkan_email(pool: MySqlPool) -> (Uji, std::sync::Arc<email_palsu::EmailPalsu>) {
    let kotak = std::sync::Arc::new(email_palsu::EmailPalsu::default());
    let mut state = StateApp::new(pool, Konfigurasi::default());
    state.email = kotak.clone();
    let app = akun_baru(&Uji { app: router(state), token: None }, "uji@takar.id").await;
    (app, kotak)
}

/// Tunggu email ke-`n` (dikirim di latar) lalu ambil kode 6 angka dari subjeknya.
async fn kode_ke(kotak: &email_palsu::EmailPalsu, n: usize) -> (String, String) {
    for _ in 0..100 {
        if let Some(e) = kotak.terkirim.lock().unwrap().get(n).cloned() {
            let kode: String = e.subjek.chars().take(6).collect();
            assert!(kode.bytes().all(|b| b.is_ascii_digit()), "{}", e.subjek);
            assert!(e.isi.contains(&kode));
            return (e.ke, kode);
        }
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
    panic!("email ke-{n} tidak terkirim");
}

#[sqlx::test]
async fn lupa_sandi_lalu_reset(pool: MySqlPool) {
    let (app, kotak) = siapkan_email(pool.clone()).await;
    // Email verifikasi otomatis saat daftar
    let (ke, _) = kode_ke(&kotak, 0).await;
    assert_eq!(ke, "uji@takar.id");

    // Email tidak terdaftar: jawaban sama (204), tidak ada email
    let (status, _) = kirim(&app.tamu(), "POST", "/api/akun/lupa-sandi", Some(json!({"email": "orang@lain.id"}))).await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    let (status, _) = kirim(&app.tamu(), "POST", "/api/akun/lupa-sandi", Some(json!({"email": " UJI@takar.id "}))).await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    let (ke, kode) = kode_ke(&kotak, 1).await;
    assert_eq!(ke, "uji@takar.id");
    assert!(kotak.terkirim.lock().unwrap()[1].subjek.contains("reset"));
    assert_eq!(kotak.terkirim.lock().unwrap().len(), 2);

    // Minta lagi dalam jeda 60 detik: tetap 204, tapi tidak ada email baru
    let (status, _) = kirim(&app.tamu(), "POST", "/api/akun/lupa-sandi", Some(json!({"email": "uji@takar.id"}))).await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    tokio::time::sleep(std::time::Duration::from_millis(200)).await;
    assert_eq!(kotak.terkirim.lock().unwrap().len(), 2);

    // Kode salah / format aneh / email lain → 422 dengan pesan sama
    let salah = if kode == "000000" { "111111" } else { "000000" };
    for (email, k) in [("uji@takar.id", salah), ("uji@takar.id", "12ab56"), ("orang@lain.id", kode.as_str())] {
        let (status, b) = kirim(
            &app.tamu(),
            "POST",
            "/api/akun/reset-sandi",
            Some(json!({"email": email, "kode": k, "sandi_baru": "sandibaru123"})),
        )
        .await;
        assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY, "{b}");
        assert_eq!(b["kode"], "KODE_TIDAK_SAH");
    }
    // Sandi baru terlalu pendek ditolak sebelum kode dipakai
    let (status, _) = kirim(
        &app.tamu(),
        "POST",
        "/api/akun/reset-sandi",
        Some(json!({"email": "uji@takar.id", "kode": kode, "sandi_baru": "pendek"})),
    )
    .await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);

    // Kode benar → langsung masuk dengan token baru; sesi lama dikeluarkan
    let (status, b) = kirim(
        &app.tamu(),
        "POST",
        "/api/akun/reset-sandi",
        Some(json!({"email": "uji@takar.id", "kode": format!(" {kode} "), "sandi_baru": "sandibaru123"})),
    )
    .await;
    assert_eq!(status, StatusCode::OK, "{b}");
    assert_eq!(b["akun"]["email_terverifikasi"], true);
    let baru = app.dengan_token(b["token"].as_str().unwrap());
    assert_eq!(kirim(&app, "GET", "/api/akun", None).await.0, StatusCode::UNAUTHORIZED);
    assert_eq!(kirim(&baru, "GET", "/api/akun", None).await.0, StatusCode::OK);
    assert_eq!(masuk(&app, "uji@takar.id", "rahasia123").await.0, StatusCode::UNAUTHORIZED);
    assert_eq!(masuk(&app, "uji@takar.id", "sandibaru123").await.0, StatusCode::OK);

    // Kode sekali pakai
    let (status, _) = kirim(
        &app.tamu(),
        "POST",
        "/api/akun/reset-sandi",
        Some(json!({"email": "uji@takar.id", "kode": kode, "sandi_baru": "lainlagi123"})),
    )
    .await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
}

#[sqlx::test]
async fn kode_hangus_setelah_lima_salah_atau_kedaluwarsa(pool: MySqlPool) {
    let (app, kotak) = siapkan_email(pool.clone()).await;
    kode_ke(&kotak, 0).await;
    kirim(&app.tamu(), "POST", "/api/akun/lupa-sandi", Some(json!({"email": "uji@takar.id"}))).await;
    let (_, kode) = kode_ke(&kotak, 1).await;
    let salah = if kode == "000000" { "111111" } else { "000000" };
    for _ in 0..5 {
        let (status, _) = kirim(
            &app.tamu(),
            "POST",
            "/api/akun/reset-sandi",
            Some(json!({"email": "uji@takar.id", "kode": salah, "sandi_baru": "sandibaru123"})),
        )
        .await;
        assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    }
    // Kode yang benar pun sudah hangus
    let (status, _) = kirim(
        &app.tamu(),
        "POST",
        "/api/akun/reset-sandi",
        Some(json!({"email": "uji@takar.id", "kode": kode, "sandi_baru": "sandibaru123"})),
    )
    .await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);

    // Kode verifikasi yang kedaluwarsa juga ditolak
    let (_, kode) = kode_ke(&kotak, 0).await;
    sqlx::query("UPDATE kode_email SET kedaluwarsa = DATE_SUB(UTC_TIMESTAMP(), INTERVAL 1 MINUTE)")
        .execute(&pool)
        .await
        .unwrap();
    let (status, _) = kirim(&app, "POST", "/api/akun/verifikasi", Some(json!({"kode": kode}))).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
}

#[sqlx::test]
async fn verifikasi_email(pool: MySqlPool) {
    let (app, kotak) = siapkan_email(pool.clone()).await;
    let (_, kode) = kode_ke(&kotak, 0).await;
    assert!(kotak.terkirim.lock().unwrap()[0].subjek.contains("verifikasi"));

    let (_, a) = kirim(&app, "GET", "/api/akun", None).await;
    assert_eq!(a["email_terverifikasi"], false);
    // Kirim ulang dalam jeda → 429
    let (status, _) = kirim(&app, "POST", "/api/akun/verifikasi/kirim", None).await;
    assert_eq!(status, StatusCode::TOO_MANY_REQUESTS);
    // Tanpa login → 401
    let (status, _) = kirim(&app.tamu(), "POST", "/api/akun/verifikasi", Some(json!({"kode": kode}))).await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);

    let salah = if kode == "000000" { "111111" } else { "000000" };
    let (status, b) = kirim(&app, "POST", "/api/akun/verifikasi", Some(json!({"kode": salah}))).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY, "{b}");
    let (status, a) = kirim(&app, "POST", "/api/akun/verifikasi", Some(json!({"kode": kode}))).await;
    assert_eq!(status, StatusCode::OK, "{a}");
    assert_eq!(a["email_terverifikasi"], true);
    assert_eq!(a["email"], "uji@takar.id");

    // Sudah terverifikasi: kirim ulang tidak mengirim apa-apa
    let (status, _) = kirim(&app, "POST", "/api/akun/verifikasi/kirim", None).await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    tokio::time::sleep(std::time::Duration::from_millis(100)).await;
    assert_eq!(kotak.terkirim.lock().unwrap().len(), 1);
}

/// Tunggu sampai `kondisi` (SQL COUNT) bernilai > 0, karena pencatatan galat berjalan di latar.
async fn tunggu_ada(pool: &MySqlPool, sql: &'static str) -> i64 {
    for _ in 0..100 {
        let n: i64 = sqlx::query_scalar(sql).fetch_one(pool).await.unwrap();
        if n > 0 {
            return n;
        }
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
    }
    panic!("tidak muncul: {sql}");
}

#[sqlx::test]
async fn laporan_galat_aplikasi(pool: MySqlPool) {
    let app = siapkan(pool.clone()).await;
    // Tanpa login boleh (crash bisa terjadi sebelum masuk)
    let laporan = json!({
        "pesan": "Null check operator used on a null value",
        "rincian": "#0 BerandaPage.build\n#1 ...",
        "lokasi": "/beranda",
        "versi_app": "1.0.0+1",
        "platform": "android 14",
    });
    let (status, _) = kirim(&app.tamu(), "POST", "/api/galat", Some(laporan.clone())).await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    // Dengan login: ditautkan ke pengguna
    let (status, _) = kirim(&app, "POST", "/api/galat", Some(json!({"pesan": "galat kedua"}))).await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    // Pesan kosong ditolak; teks kepanjangan dipotong
    let (status, _) = kirim(&app.tamu(), "POST", "/api/galat", Some(json!({"pesan": "  "}))).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    let panjang = "x".repeat(2000);
    let (status, _) = kirim(&app.tamu(), "POST", "/api/galat", Some(json!({"pesan": panjang}))).await;
    assert_eq!(status, StatusCode::NO_CONTENT);

    let baris: Vec<(String, Option<String>, Option<i64>)> = sqlx::query_as(
        "SELECT sumber, lokasi, pengguna_id FROM laporan_galat ORDER BY id",
    )
    .fetch_all(&pool)
    .await
    .unwrap();
    assert_eq!(baris.len(), 3);
    assert_eq!(baris[0], ("APP".into(), Some("/beranda".into()), None));
    assert!(baris[1].2.is_some());
    let maks: i64 = sqlx::query_scalar("SELECT MAX(CHAR_LENGTH(pesan)) FROM laporan_galat")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(maks, 500);

    // Dibatasi 20 laporan per IP per 15 menit
    let mut terakhir = StatusCode::OK;
    for _ in 0..20 {
        terakhir = kirim(&app.tamu(), "POST", "/api/galat", Some(json!({"pesan": "banjir"}))).await.0;
    }
    assert_eq!(terakhir, StatusCode::TOO_MANY_REQUESTS);
}

#[sqlx::test]
async fn galat_server_5xx_tercatat_tanpa_bocor_ke_pengguna(pool: MySqlPool) {
    let app = siapkan(pool.clone()).await;
    // Rusak database sementara supaya GET /channel gagal
    sqlx::query("RENAME TABLE channel_jual TO channel_jual_cadang").execute(&pool).await.unwrap();
    let (status, b) = kirim(&app, "GET", "/api/channel", None).await;
    assert_eq!(status, StatusCode::INTERNAL_SERVER_ERROR);
    assert_eq!(b["kode"], "DATABASE");
    // Detail teknis tidak dikirim ke aplikasi
    assert!(b.get("rincian").is_none(), "{b}");
    assert!(!b.to_string().contains("channel_jual"), "{b}");
    sqlx::query("RENAME TABLE channel_jual_cadang TO channel_jual").execute(&pool).await.unwrap();

    tunggu_ada(&pool, "SELECT COUNT(*) FROM laporan_galat WHERE sumber = 'SERVER'").await;
    let (pesan, lokasi, rincian): (String, String, String) = sqlx::query_as(
        "SELECT pesan, lokasi, rincian FROM laporan_galat WHERE sumber = 'SERVER'",
    )
    .fetch_one(&pool)
    .await
    .unwrap();
    assert!(pesan.starts_with("500 "), "{pesan}");
    assert_eq!(lokasi, "GET /api/channel");
    assert!(rincian.contains("channel_jual"), "{rincian}");
}

#[sqlx::test]
async fn halaman_admin(pool: MySqlPool) {
    let (ani, kotak) = siapkan_email(pool.clone()).await;
    let budi = akun_baru(&ani, "budi@warung.id").await;
    kode_ke(&kotak, 1).await; // email verifikasi budi

    // Bukan admin: semua endpoint admin seolah tidak ada
    for (metode, uri) in [
        ("GET", "/api/admin/ringkasan"),
        ("GET", "/api/admin/pengguna"),
        ("GET", "/api/admin/galat"),
        ("GET", "/api/admin/log"),
        ("POST", "/api/admin/pengguna/1/keluarkan"),
    ] {
        let (status, _) = kirim(&ani, metode, uri, None).await;
        assert_eq!(status, StatusCode::NOT_FOUND, "{metode} {uri}");
        assert_eq!(kirim(&ani.tamu(), metode, uri, None).await.0, StatusCode::UNAUTHORIZED);
    }
    let (_, a) = kirim(&ani, "GET", "/api/akun", None).await;
    assert_eq!(a["admin"], false);

    assert_eq!(kirim(&ani, "GET", "/api/admin/2fa", None).await.0, StatusCode::NOT_FOUND);

    takar_server::db::admin::atur_admin(&pool, "uji@takar.id", true).await.unwrap();
    let (_, a) = kirim(&ani, "GET", "/api/akun", None).await;
    assert_eq!(a["admin"], true);

    // Admin tanpa 2FA: data admin terkunci (403) sampai 2FA diaktifkan lewat perintah server.
    let (status, e) = kirim(&ani, "GET", "/api/admin/ringkasan", None).await;
    assert_eq!(status, StatusCode::FORBIDDEN, "{e}");
    assert_eq!(e["kode"], "PERLU_KODE_ADMIN");
    let (_, st) = kirim(&ani, "GET", "/api/admin/2fa", None).await;
    assert_eq!(st, json!({"aktif": false, "terverifikasi": false}));
    let (status, _) = kirim(&ani, "POST", "/api/admin/2fa", Some(json!({"kode": "123456"}))).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);

    let rahasia = [7u8; 20];
    takar_server::db::admin::atur_totp(&pool, "uji@takar.id", Some(&rahasia)).await.unwrap();
    let (status, e) = kirim(&ani, "GET", "/api/admin/ringkasan", None).await;
    assert_eq!((status, e["kode"].clone()), (StatusCode::FORBIDDEN, json!("PERLU_KODE_ADMIN")));
    let detik = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_secs();
    let kode = takar_server::keamanan::kode_totp(&rahasia, detik / 30);
    let salah = if kode == "000000" { "111111" } else { "000000" };
    let (status, _) = kirim(&ani, "POST", "/api/admin/2fa", Some(json!({"kode": salah}))).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    // Pengguna biasa tidak bisa memakai endpoint 2FA
    assert_eq!(
        kirim(&budi, "POST", "/api/admin/2fa", Some(json!({"kode": kode}))).await.0,
        StatusCode::NOT_FOUND
    );
    let (status, st) = kirim(&ani, "POST", "/api/admin/2fa", Some(json!({"kode": kode}))).await;
    assert_eq!(status, StatusCode::OK, "{st}");
    assert_eq!(st, json!({"aktif": true, "terverifikasi": true}));
    // Kode yang sama tidak bisa dipakai ulang (mis. dari sesi lain yang menyadap)
    let ani2 = {
        let (_, m) = kirim(
            &ani.tamu(),
            "POST",
            "/api/akun/masuk",
            Some(json!({"email": "uji@takar.id", "sandi": "rahasia123"})),
        )
        .await;
        ani.dengan_token(m["token"].as_str().unwrap())
    };
    let (status, _) = kirim(&ani2, "POST", "/api/admin/2fa", Some(json!({"kode": kode}))).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(kirim(&ani2, "GET", "/api/admin/ringkasan", None).await.0, StatusCode::FORBIDDEN);

    let (status, r) = kirim(&ani, "GET", "/api/admin/ringkasan", None).await;
    assert_eq!(status, StatusCode::OK, "{r}");
    assert_eq!(r["jumlah_pengguna"], 2);
    assert_eq!(r["baru_7_hari"], 2);
    assert_eq!(r["pro_aktif"], 0);

    // Daftar & cari (email atau nama usaha), terbaru dulu
    let (_, semua) = kirim(&ani, "GET", "/api/admin/pengguna", None).await;
    assert_eq!(semua.as_array().unwrap().len(), 2);
    assert_eq!(semua[0]["email"], "budi@warung.id");
    assert!(semua[0]["terakhir_masuk"].is_string());
    let (_, cari) = kirim(&ani, "GET", "/api/admin/pengguna?cari=WARUNG", None).await;
    assert_eq!(cari.as_array().unwrap().len(), 1);
    let (_, cari) = kirim(&ani, "GET", "/api/admin/pengguna?cari=%25", None).await;
    assert_eq!(cari.as_array().unwrap().len(), 0, "% dianggap huruf biasa");
    let (_, kosong) = kirim(&ani, "GET", "/api/admin/pengguna?halaman=1", None).await;
    assert_eq!(kosong.as_array().unwrap().len(), 0);
    let id_budi = semua[0]["id"].as_i64().unwrap();

    // Beri & cabut Pro
    let uri_pro = format!("/api/admin/pengguna/{id_budi}/pro");
    let (status, _) = kirim(&ani, "POST", &uri_pro, Some(json!({"hari": 5000}))).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    let (status, p) = kirim(&ani, "POST", &uri_pro, Some(json!({"hari": 30}))).await;
    assert_eq!(status, StatusCode::OK, "{p}");
    assert_eq!(p["pro"], true);
    assert_eq!(kirim(&budi, "GET", "/api/akun", None).await.1["pro"], true);
    let (_, p) = kirim(&ani, "POST", &uri_pro, Some(json!({"hari": 0}))).await;
    assert_eq!(p["pro"], false);
    let (_, p) = kirim(&ani, "POST", &uri_pro, Some(json!({"hari": 0}))).await;
    assert_eq!(p["pro"], false, "cabut dua kali tetap aman");
    let (status, _) = kirim(&ani, "POST", "/api/admin/pengguna/999999/pro", Some(json!({"hari": 1}))).await;
    assert_eq!(status, StatusCode::NOT_FOUND);

    // Kirim kode reset: email sampai ke budi, admin tidak melihat kodenya
    let uri_reset = format!("/api/admin/pengguna/{id_budi}/kirim-reset");
    let (status, b) = kirim(&ani, "POST", &uri_reset, None).await;
    assert_eq!(status, StatusCode::NO_CONTENT, "{b}");
    assert_eq!(b, Value::Null);
    let (ke, _) = kode_ke(&kotak, 2).await;
    assert_eq!(ke, "budi@warung.id");
    assert_eq!(kirim(&ani, "POST", &uri_reset, None).await.0, StatusCode::TOO_MANY_REQUESTS);

    // Keluarkan budi dari semua HP
    let (status, k) = kirim(&ani, "POST", &format!("/api/admin/pengguna/{id_budi}/keluarkan"), None).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(k["jumlah"], 1);
    assert_eq!(kirim(&budi, "GET", "/api/akun", None).await.0, StatusCode::UNAUTHORIZED);

    // Laporan galat: daftar, saring, kosongkan
    kirim(&budi.tamu(), "POST", "/api/galat", Some(json!({"pesan": "crash"}))).await;
    let (_, g) = kirim(&ani, "GET", "/api/admin/galat?sumber=APP", None).await;
    assert_eq!(g.as_array().unwrap().len(), 1);
    assert_eq!(g[0]["pesan"], "crash");
    let (_, g) = kirim(&ani, "GET", "/api/admin/galat?sumber=SERVER", None).await;
    assert_eq!(g.as_array().unwrap().len(), 0);
    assert_eq!(kirim(&ani, "GET", "/api/admin/galat?sumber=X", None).await.0, StatusCode::UNPROCESSABLE_ENTITY);
    let (_, h) = kirim(&ani, "DELETE", "/api/admin/galat", None).await;
    assert_eq!(h["jumlah"], 1);

    // Jejak admin: terbaru dulu
    let (_, log) = kirim(&ani, "GET", "/api/admin/log", None).await;
    let aksi: Vec<&str> = log.as_array().unwrap().iter().map(|l| l["aksi"].as_str().unwrap()).collect();
    assert_eq!(aksi, ["HAPUS_GALAT", "KELUARKAN", "KIRIM_RESET", "CABUT_PRO", "CABUT_PRO", "BERI_PRO", "MASUK_2FA"]);
    assert_eq!(log[1]["target_email"], "budi@warung.id");
    assert_eq!(log[1]["admin"], "uji@takar.id");

    // Cabut admin → kembali 404
    takar_server::db::admin::atur_admin(&pool, "uji@takar.id", false).await.unwrap();
    assert_eq!(kirim(&ani, "GET", "/api/admin/ringkasan", None).await.0, StatusCode::NOT_FOUND);
    assert!(takar_server::db::admin::atur_admin(&pool, "tidak@ada.id", true).await.is_err());
}

#[sqlx::test]
async fn web_admin_disajikan_dengan_csp_ketat(pool: MySqlPool) {
    let app = router_uji(pool);
    for (uri, tipe, isi) in [
        ("/admin", "text/html", "Takar Admin"),
        ("/admin/", "text/html", "admin.js"),
        ("/admin/admin.js", "text/javascript", "/admin/pengguna"),
        ("/admin/admin.css", "text/css", "--lime"),
        ("/admin/admin.css", "text/css", "nav-melayang"),
    ] {
        let resp = app
            .clone()
            .oneshot(Request::builder().uri(uri).body(Body::empty()).unwrap())
            .await
            .unwrap();
        assert_eq!(resp.status(), StatusCode::OK, "{uri}");
        let h = resp.headers();
        assert!(h["content-type"].to_str().unwrap().starts_with(tipe), "{uri}");
        let csp = h["content-security-policy"].to_str().unwrap();
        assert!(csp.contains("script-src 'self'") && csp.contains("frame-ancestors 'none'"));
        assert!(!csp.contains("unsafe-inline"));
        assert_eq!(h["x-frame-options"], "DENY");
        assert_eq!(h["x-robots-tag"], "noindex, nofollow");
        assert_eq!(h["strict-transport-security"], "max-age=31536000");
        let body = resp.into_body().collect().await.unwrap().to_bytes();
        let teks = String::from_utf8(body.to_vec()).unwrap();
        assert!(teks.contains(isi), "{uri}");
        // Data dari server selalu lewat textContent, tidak pernah dirakit jadi HTML.
        assert!(!teks.contains("innerHTML") && !teks.contains("insertAdjacentHTML"), "{uri}");
    }
    // Berkas lain di /admin tidak ada
    let resp = app
        .oneshot(Request::builder().uri("/admin/rahasia.txt").body(Body::empty()).unwrap())
        .await
        .unwrap();
    assert_eq!(resp.status(), StatusCode::NOT_FOUND);
}

#[sqlx::test]
async fn halaman_publik_privasi_syarat_hapus_akun(pool: MySqlPool) {
    let app = router_uji(pool);
    for (uri, tipe, isi) in [
        ("/privasi", "text/html", "Kebijakan Privasi"),
        ("/syarat", "text/html", "Syarat Layanan"),
        ("/hapus-akun", "text/html", "hapus-akun.js"),
        ("/web/hapus-akun.js", "text/javascript", "/api/akun/hapus"),
        ("/web/publik.css", "text/css", "--lime"),
    ] {
        let resp = app
            .clone()
            .oneshot(Request::builder().uri(uri).body(Body::empty()).unwrap())
            .await
            .unwrap();
        assert_eq!(resp.status(), StatusCode::OK, "{uri}");
        let h = resp.headers();
        assert!(h["content-type"].to_str().unwrap().starts_with(tipe), "{uri}");
        let csp = h["content-security-policy"].to_str().unwrap();
        assert!(csp.contains("script-src 'self'") && !csp.contains("unsafe-inline"), "{uri}");
        let body = resp.into_body().collect().await.unwrap().to_bytes();
        let teks = String::from_utf8(body.to_vec()).unwrap();
        assert!(teks.contains(isi), "{uri}");
        assert!(!teks.contains("{{"), "isian kosong di {uri}");
        assert!(!teks.contains("innerHTML"), "{uri}");
    }
}

/// Alur yang dijalankan halaman /hapus-akun: masuk → hapus dengan sandi yang sama.
#[sqlx::test]
async fn hapus_akun_lewat_alur_web(pool: MySqlPool) {
    let dasar = Uji { app: router_uji(pool.clone()), token: None };
    let ani = akun_baru(&dasar, "hapus@takar.id").await;
    drop(ani);
    let (status, masuk) = kirim(
        &dasar,
        "POST",
        "/api/akun/masuk",
        Some(json!({ "email": "hapus@takar.id", "sandi": "rahasia123" })),
    )
    .await;
    assert_eq!(status, StatusCode::OK, "{masuk}");
    let sesi = dasar.dengan_token(masuk["token"].as_str().unwrap());
    let (status, _) = kirim(&sesi, "POST", "/api/akun/hapus", Some(json!({ "sandi": "rahasia123" }))).await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    let sisa: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM pengguna").fetch_one(&pool).await.unwrap();
    assert_eq!(sisa, 0);
    let (status, _) = kirim(&sesi, "GET", "/api/akun", None).await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);
}

#[sqlx::test]
async fn kerja_berat_dibatasi_per_akun(pool: MySqlPool) {
    let ani = siapkan(pool.clone()).await;
    for _ in 0..30 {
        assert_eq!(kirim(&ani, "GET", "/api/cadangan", None).await.0, StatusCode::OK);
    }
    let (status, e) = kirim(&ani, "GET", "/api/cadangan", None).await;
    assert_eq!(status, StatusCode::TOO_MANY_REQUESTS, "{e}");
    // Akun lain tidak ikut terkena, dan permintaan biasa tetap jalan.
    let budi = akun_baru(&ani, "budi@takar.id").await;
    assert_eq!(kirim(&budi, "GET", "/api/cadangan", None).await.0, StatusCode::OK);
    assert_eq!(kirim(&ani, "GET", "/api/bahan", None).await.0, StatusCode::OK);
}

#[sqlx::test]
async fn cadangan_raksasa_ditolak(pool: MySqlPool) {
    let ani = siapkan(pool.clone()).await;
    let (_, mut c) = kirim(&ani, "GET", "/api/cadangan", None).await;
    let channel: Vec<_> = (0..51)
        .map(|i| json!({ "nama": format!("Channel {i}"), "komisi_persen": "0", "bawaan": false }))
        .collect();
    c["channel"] = json!(channel);
    let (status, e) = kirim(&ani, "POST", "/api/cadangan", Some(c)).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY, "{e}");
    assert!(e["pesan"].as_str().unwrap().contains("terlalu besar"), "{e}");
}

#[sqlx::test]
async fn biaya_bahan_per_satuan_untuk_form(pool: MySqlPool) {
    let app = siapkan(pool).await;
    let bahan = |harga: i64, jumlah: f64, satuan: &str, susut: f64| {
        json!({
            "nama": "", "kategori": "Bumbu", "harga_beli": harga,
            "jumlah_beli": jumlah, "satuan_beli": satuan, "susut_persen": susut
        })
    };
    // Cabai Rp40.000 / 1 kg, susut 10% → Rp44,44 per gram yang terpakai
    let (status, b) =
        kirim(&app, "POST", "/api/hitung/biaya-bahan", Some(bahan(40_000, 1.0, "kg", 10.0))).await;
    assert_eq!(status, StatusCode::OK, "{b}");
    assert_eq!(b["biaya_per_satuan"], 44.44);
    assert_eq!(b["satuan"], "gram");

    let (_, b) =
        kirim(&app, "POST", "/api/hitung/biaya-bahan", Some(bahan(36_000, 2.0, "L", 0.0))).await;
    assert_eq!((b["biaya_per_satuan"].as_f64(), b["satuan"].as_str()), (Some(18.0), Some("ml")));

    let (_, b) =
        kirim(&app, "POST", "/api/hitung/biaya-bahan", Some(bahan(30_000, 15.0, "butir", 0.0))).await;
    assert_eq!((b["biaya_per_satuan"].as_f64(), b["satuan"].as_str()), (Some(2000.0), Some("butir")));

    // Susut di luar 0–90% ditolak
    let (status, _) =
        kirim(&app, "POST", "/api/hitung/biaya-bahan", Some(bahan(10_000, 1.0, "kg", 95.0))).await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
}

/// Pesan Pub/Sub berisi notifikasi Google Play (RTDN) untuk satu token.
fn pesan_rtdn(paket: &str, token: &str) -> Value {
    use base64::Engine;
    let isi = json!({
        "version": "1.0",
        "packageName": paket,
        "eventTimeMillis": "1765400000000",
        "subscriptionNotification": {
            "version": "1.0",
            "notificationType": 4,
            "purchaseToken": token,
            "subscriptionId": "takar_pro"
        }
    });
    json!({
        "message": {
            "data": base64::engine::general_purpose::STANDARD.encode(isi.to_string()),
            "messageId": "1"
        },
        "subscription": "projects/x/subscriptions/takar-rtdn"
    })
}

#[sqlx::test]
async fn rtdn_google_play_mengaktifkan_pro_tanpa_aplikasi(pool: MySqlPool) {
    use std::sync::Arc;
    use takar_server::domain::langganan::LanggananPlay;

    const KUNCI: &str = "kunci-rtdn-uji-yang-cukup-panjang";
    const PAKET: &str = "id.takar.takar";
    let palsu = Arc::new(play_palsu::PlayPalsu::default());
    let mut state = StateApp::new(
        pool.clone(),
        Konfigurasi {
            produk_pro: vec!["takar_pro".into()],
            play_paket: PAKET.into(),
            rtdn_kunci: Some(KUNCI.into()),
            ..Default::default()
        },
    );
    state.play = Some(palsu.clone());
    let dasar = Uji { app: router(state), token: None };
    let ani = akun_baru(&dasar, "ani@takar.id").await;
    let id_ani = kirim(&ani, "GET", "/api/akun", None).await.1["id_tagihan"].as_str().unwrap().to_string();

    let langganan = |status: &str, sampai: &str| LanggananPlay {
        status: status.into(),
        perlu_diakui: true,
        id_akun: Some(id_ani.clone()),
        item: vec![("takar_pro".into(), Some(sampai.into()))],
    };
    // Pembayaran tertunda (mis. di minimarket) selesai saat aplikasi tertutup.
    palsu.data.lock().unwrap().insert(
        "token-tertunda".into(),
        langganan("SUBSCRIPTION_STATE_ACTIVE", "2099-01-01T00:00:00Z"),
    );
    let url = format!("/api/langganan/rtdn?kunci={KUNCI}");
    let tamu = dasar.tamu();

    // Kunci salah / tanpa kunci → 404, tidak ada yang berubah.
    for u in ["/api/langganan/rtdn?kunci=salah", "/api/langganan/rtdn"] {
        let (status, _) = kirim(&tamu, "POST", u, Some(pesan_rtdn(PAKET, "token-tertunda"))).await;
        assert_eq!(status, StatusCode::NOT_FOUND);
    }
    // Paket lain / token tidak dikenal / isi rusak → diterima (204) tapi diabaikan.
    for body in [
        pesan_rtdn("com.lain", "token-tertunda"),
        pesan_rtdn(PAKET, "token-asing"),
        pesan_rtdn(PAKET, "../x"),
        json!({ "message": { "data": "bukan base64!!" } }),
    ] {
        let (status, _) = kirim(&tamu, "POST", &url, Some(body)).await;
        assert_eq!(status, StatusCode::NO_CONTENT);
    }
    assert_eq!(kirim(&ani, "GET", "/api/akun", None).await.1["pro"], false);
    assert!(palsu.diakui.lock().unwrap().is_empty());

    // Notifikasi sah: pemilik dicari dari id tagihan di Google, Pro aktif & di-acknowledge.
    let (status, _) = kirim(&tamu, "POST", &url, Some(pesan_rtdn(PAKET, "token-tertunda"))).await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    let a = kirim(&ani, "GET", "/api/akun", None).await.1;
    assert_eq!(a["pro"], true, "{a}");
    assert_eq!(a["pro_sampai"], "2099-01-01T00:00:00Z");
    assert_eq!(palsu.diakui.lock().unwrap().as_slice(), ["token-tertunda"]);

    // Langganan berakhir (EXPIRED) → notifikasi berikutnya mencabut Pro.
    palsu.data.lock().unwrap().insert(
        "token-tertunda".into(),
        langganan("SUBSCRIPTION_STATE_EXPIRED", "2020-01-01T00:00:00Z"),
    );
    let (status, _) = kirim(&tamu, "POST", &url, Some(pesan_rtdn(PAKET, "token-tertunda"))).await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    assert_eq!(kirim(&ani, "GET", "/api/akun", None).await.1["pro"], false);

    // Server tanpa TAKAR_PLAY_RTDN_KUNCI: alamatnya tidak ada.
    let tanpa = siapkan(pool.clone()).await;
    let (status, _) = kirim(&tanpa.tamu(), "POST", &url, Some(pesan_rtdn(PAKET, "token-tertunda"))).await;
    assert_eq!(status, StatusCode::NOT_FOUND);
}
