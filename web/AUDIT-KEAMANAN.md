# Audit keamanan landing page Takar

Tanggal: 11 Desember 2026 · Cakupan: `web/` (Django + React) dan situs
https://takar-web.sahrulashar.site yang sedang berjalan di VPS.

## Ringkasan

Tidak ditemukan celah kritis. Ada 6 temuan dan semuanya sudah diperbaiki serta diuji ulang di
situs yang berjalan. Tersisa 2 hal yang harus diatur di dashboard Cloudflare (lihat bagian
"Perlu tindakan").

## Yang diperiksa

| Area | Cara | Hasil |
|---|---|---|
| Kode berbahaya (XSS, SQL mentah, `csrf_exempt`, `mark_safe`, `innerHTML`, `eval`) | Tinjau kode | Tidak ada |
| Dependensi npm (React, Vite, lucide) | `npm audit` | 0 celah |
| Dependensi Python (Django 6.1.4, Gunicorn, WhiteNoise) | `pip-audit` | 0 celah |
| Pengaturan Django produksi | `manage.py check --deploy` | Bersih (2 peringatan HSTS subdomain sengaja dimatikan) |
| CSRF formulir | Uji langsung: tanpa token, Origin asing | Ditolak 403 |
| Batas kiriman formulir | 6 kiriman dari satu IP | Ke-6 ditolak 429 |
| Kiriman sangat besar (3 MB) | Uji langsung | Ditolak 400 |
| Header `Host` palsu | Uji langsung | Ditolak 400 |
| Bocor info error / berkas sensitif (`.env`, `settings.py`, sourcemap) | Uji langsung | Tidak bocor (404 polos, `DEBUG` mati) |
| Enumerasi email terdaftar | Tinjau kode + tes | Jawaban sama untuk email baru & lama |
| Container | Cek di VPS | Non-root (uid 10001), filesystem hanya-baca, semua capability dicabut, tanpa port publik |
| Rahasia | Cek di VPS | `SECRET_KEY` acak 50 karakter, `.env` izin 600, tidak di Git |

## Temuan & perbaikan

| # | Temuan | Risiko | Perbaikan |
|---|---|---|---|
| 1 | `http://` tidak dialihkan ke `https://`; login `/kelola/` bisa terkirim tanpa enkripsi | Sedang | `SECURE_SSL_REDIRECT` + HSTS 1 tahun |
| 2 | Login `/kelola/` tanpa batas percobaan (Django admin tidak punya bawaan) | Sedang | Maks. 10 percobaan / 15 menit per IP (`situs/keamanan.py`) |
| 3 | Unduhan CSV pendaftar rentan *CSV injection* (isian `=…` dijalankan Excel sebagai rumus) | Sedang | Sel diawali `= + - @` diberi `'` |
| 4 | Belum ada Content-Security-Policy | Rendah | CSP ketat: skrip/huruf hanya dari situs sendiri (+ Cloudflare Web Analytics) |
| 5 | Belum ada Permissions-Policy | Rendah | Kamera, mikrofon, lokasi, pembayaran, USB dimatikan |
| 6 | `index.html` mentah ikut disajikan di `/static/index.html` | Info | Tidak ikut `collectstatic` lagi |

Tambahan: batas ukuran kiriman 256 KB, sesi `/kelola/` berakhir setelah 12 jam.
Tes otomatis: 12 tes (`manage.py test`), termasuk CSV injection, batas login, dan header keamanan.

## Perlu tindakan (dashboard Cloudflare, domain `sahrulashar.site`)

1. **SSL/TLS → Edge Certificates → Minimum TLS Version → TLS 1.2.** Saat ini TLS 1.1 (usang)
   masih diterima. Berlaku untuk semua subdomain, aman untuk browser & HP modern.
2. **SSL/TLS → Edge Certificates → Always Use HTTPS → On.** Django sudah mengalihkan sendiri,
   tapi ini melindungi juga subdomain lain.

Opsional, lapisan ekstra untuk halaman kelola: **Zero Trust → Access → Applications** →
lindungi `takar-web.sahrulashar.site/kelola` dengan kode email (hanya email Anda yang bisa membuka).

## Catatan

- Batas kiriman & login disimpan di memori proses (Gunicorn 1 proses). Reset saat container
  dijalankan ulang, dan itu disengaja: sederhana, tanpa Redis.
- Spam dari banyak IP sekaligus tidak tertahan batas per IP. Jika suatu saat terjadi, tambah
  Cloudflare Turnstile di formulir.
