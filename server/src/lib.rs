//! Server Takar: REST API (Axum) di atas MySQL (sqlx), dengan logika hitung di `domain/`.

pub mod api;
pub mod db;
pub mod domain;
pub mod error;
