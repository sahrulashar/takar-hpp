//! Menjalankan server Takar.
//!
//! Konfigurasi dibaca dari environment / file `.env`:
//! - `DATABASE_URL`  mis. `mysql://takar:PASSWORD@127.0.0.1:3306/takar`
//! - `TAKAR_ALAMAT`  alamat server, default `127.0.0.1:8080`

use takar_server::api::{router, StateApp};
use takar_server::db;
use tracing_subscriber::EnvFilter;

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    dotenvy::dotenv().ok();
    tracing_subscriber::fmt()
        .with_env_filter(
            EnvFilter::try_from_default_env().unwrap_or_else(|_| EnvFilter::new("info,sqlx=warn")),
        )
        .init();

    let url = std::env::var("DATABASE_URL")
        .map_err(|_| "DATABASE_URL belum diatur. Salin server/.env.example menjadi server/.env")?;
    let alamat = std::env::var("TAKAR_ALAMAT").unwrap_or_else(|_| "127.0.0.1:8080".into());

    let pool = db::sambung(&url).await?;
    db::migrasi(&pool).await?;
    let usaha_id = db::usaha::pastikan_ada(&pool).await?;

    let app = router(StateApp { pool, usaha_id });
    let listener = tokio::net::TcpListener::bind(&alamat).await?;
    tracing::info!("Server Takar jalan di http://{alamat} (usaha #{usaha_id})");
    axum::serve(listener, app)
        .with_graceful_shutdown(async {
            tokio::signal::ctrl_c().await.ok();
            tracing::info!("Server berhenti");
        })
        .await?;
    Ok(())
}
