# Takar

Kalkulator HPP & resep untuk UMKM F&B: hitung modal per porsi, harga jual (termasuk komisi ojol),
titik impas, dan peringatan margin.

```
HP (Flutter)  ──HTTP/JSON──►  server/ (Rust, Axum)  ──►  MySQL 8
                               └─ domain/: semua rumus HPP, harga, BEP, simulasi
```

| Folder | Isi |
|---|---|
| `lib/` | Aplikasi Flutter (UI saja, tanpa rumus) |
| `server/src/domain/` | Logika hitung murni (tanpa database), dengan unit test |
| `server/src/db/` | Penyimpanan MySQL (sqlx) |
| `server/src/api/` | REST API untuk aplikasi |
| `server/migrations/` | Skema database |

## Menjalankan untuk pengembangan (Windows)

### 1. Database (sekali saja)
Buat database & user `takar` di MySQL, lalu isi `server/.env` (contoh: `server/.env.example`):

```powershell
mysql -u root -p -e "source I:/BackUp_D/aplikasi_SaaS_takar_kalkulator/takar/server/db/setup_dev.sql"
```

`server/.env` dan `server/db/setup_dev.sql` berisi password, jadi tidak di-commit.

### 2. Server
```powershell
cd server
cargo run
```
Migrasi berjalan otomatis. Server jalan di `http://127.0.0.1:8080` (cek: `/api/kesehatan`).

### 3. Aplikasi di HP (USB)
```powershell
adb reverse tcp:8080 tcp:8080
flutter run
```
`adb reverse` meneruskan `127.0.0.1:8080` di HP ke server di PC. Alamat server lain
(mis. PC di Wi-Fi yang sama) bisa diganti di aplikasi: **Lainnya → Data & server → Alamat server**.

### 4. APK rilis & instal di HP
Lihat [PANDUAN-INSTAL.md](PANDUAN-INSTAL.md): build APK per-ABI, server lewat Wi-Fi,
backup/pulihkan data, dan kunci rilis.

## Akun & Pro (Fase 7)

Semua endpoint data butuh `Authorization: Bearer <token>` dari `POST /api/akun/daftar`
atau `/api/akun/masuk`. Paket gratis 5 resep; Pro lewat Google Play
(`POST /api/langganan/google`, diverifikasi server ke Google) atau perintah admin
`cargo run -- pro <email> <hari>`. Data lama: `cargo run -- tautkan <email> 1`.
Detail & deploy Docker: lihat [PANDUAN-INSTAL.md](PANDUAN-INSTAL.md) bagian 8–9.

## Test
```powershell
cd server
cargo test
```
Test database memakai `#[sqlx::test]`: setiap test mendapat database MySQL sementara sendiri.

```powershell
flutter test
```
