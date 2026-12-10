# Uji coba Takar di komputer sendiri (Docker + Cloudflare)

Menjalankan MySQL + server Takar di Docker Desktop, lalu (opsional) membukanya ke internet
lewat Cloudflare Tunnel supaya HP bisa memakai server tanpa kabel USB.
Untuk VPS sungguhan pakai [`../deploy/`](../deploy/).

Semua perintah dijalankan di PowerShell dari folder ini:

```powershell
cd I:\BackUp_D\aplikasi_SaaS_takar_kalkulator\takar\server\uji-lokal
```

## 1. Pertama kali

```powershell
.\siapkan.ps1                  # buat .env berisi sandi MySQL acak (tidak ditampilkan)
docker compose up -d --build   # build server (±5 menit pertama kali) lalu nyalakan
```

Cek: buka <http://127.0.0.1:8090/api/kesehatan> → `{"database":"ok","status":"ok"}`.
Port 8090 dipakai supaya tidak bentrok dengan `cargo run` (8080).

Database di Docker mulai kosong. Untuk menyalin akun & data dari MySQL lokal
(yang dipakai `cargo run`), termasuk data demo:

```powershell
.\impor-data-lokal.ps1         # data di Docker DITIMPA
```

## 2. Buka ke internet lewat Cloudflare

### Cara cepat (tanpa akun & domain)

```powershell
docker compose --profile cepat up -d
docker compose logs cloudflared-cepat | Select-String trycloudflare
```

Muncul alamat seperti `https://kata-kata-acak.trycloudflare.com`. Alamat ini **berganti
setiap kali tunnel dinyalakan ulang**, jadi cocok untuk demo singkat.

### Cara tetap (domain sendiri, mis. `takar.sahrulashar.site`)

1. Cloudflare dashboard → **Zero Trust → Networks → Tunnels → Create a tunnel**
   (Cloudflared). Atau pakai tunnel yang sudah ada.
2. Salin **token** dari langkah "Install connector" (teks panjang setelah `--token`),
   tempel ke `TUNNEL_TOKEN=` di `.env`. Token ini rahasia, jangan dibagikan.
3. Tab **Public Hostname** → tambah: subdomain/domain pilihanmu, Service `HTTP`,
   URL `takar:8080`.
4. Nyalakan:

   ```powershell
   docker compose --profile tunnel up -d
   ```

## 3. Sambungkan aplikasi di HP

Di aplikasi: halaman masuk → **Ganti alamat server** (atau Lainnya → ⚙ Pengaturan →
Alamat server), isi alamat `https://...` dari langkah 2.

## Perintah sehari-hari

| Perlu | Perintah |
|---|---|
| Lihat status | `docker compose ps` |
| Lihat log server (termasuk kode verifikasi email) | `docker compose logs -f takar` |
| Kode verifikasi saja | `docker compose logs takar \| Select-String EMAIL` |
| Update setelah kode server berubah | `docker compose up -d --build` |
| Matikan (data tetap aman) | `docker compose --profile cepat --profile tunnel down` |
| Hapus semua data uji | `docker compose down -v` |

Data MySQL disimpan di volume Docker `takar-uji_mysql-data`, jadi tetap ada walau container
dimatikan atau dibuat ulang. Hanya `down -v` yang menghapusnya.
