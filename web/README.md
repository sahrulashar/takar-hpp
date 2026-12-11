# Landing page Takar

- `frontend/` React + Vite: isi halaman (`src/App.jsx`), gaya (`src/index.css`),
  angka & harga yang sering diubah (`src/konten.js`).
- `backend/` Django: menyajikan hasil build React, API daftar tunggu
  (`POST /api/daftar-tunggu`), dan halaman kelola di `/kelola/` (lihat & unduh CSV pendaftar).

## Jalankan di komputer sendiri

```powershell
cd I:\BackUp_D\aplikasi_SaaS_takar_kalkulator\takar\web\frontend
npm install
npm run build
cd ..\backend
python -m venv .venv
.venv\Scripts\pip install -r requirements.txt
$env:DJANGO_DEBUG = '1'
.venv\Scripts\python manage.py migrate
.venv\Scripts\python manage.py runserver
```

Buka <http://127.0.0.1:8000>. Saat mengubah tampilan, `npm run dev` (di `frontend`) memberi
pratinjau langsung di <http://localhost:5173> (formulir diteruskan ke Django di port 8000).

Tes backend: `$env:DJANGO_DEBUG='1'; .venv\Scripts\python manage.py test`

## Di VPS

Kode ada di `/opt/takar/web`, `.env` (rahasia Django) dibuat di VPS dan tidak di-commit.
Container tersambung ke jaringan `takar_tunnel` dengan nama `takar-web`, sama seperti server
Takar, jadi tunnel Cloudflare yang sama bisa meneruskan ke sini.

**Update setelah kode berubah** (dari PC, folder `takar`):

```powershell
git -c core.autocrlf=false archive --format=tar HEAD web | ssh root@72.62.126.45 "cd /opt/takar && tar -x -f -"
ssh root@72.62.126.45 "cd /opt/takar/web && docker compose up -d --build"
```

**Alamat publik:** Cloudflare → Zero Trust → Networks → Tunnels → tunnel *portfolio* →
Public Hostname → Add: `takar-web` . `sahrulashar.site`, Type `HTTP`, URL `takar-web:8000`.
Kalau domainnya diganti, ubah juga `WEB_DOMAIN` di `/opt/takar/web/.env` lalu
`docker compose up -d` (Django menolak alamat yang tidak terdaftar di situ).

**Akun halaman kelola** (sekali; kata sandi diketik sendiri, minimal 12 karakter):

```bash
cd /opt/takar/web && docker compose exec web python manage.py createsuperuser
```

Lalu buka `https://takar-web.sahrulashar.site/kelola/`.

**Data** (daftar tunggu & akun kelola) ada di volume Docker `takar-web_web-data`
(SQLite). Salin cadangan:

```bash
docker compose -f /opt/takar/web/docker-compose.yml exec -T web \
  python -c "import sqlite3,sys; s=sqlite3.connect('/data/db.sqlite3'); d=sqlite3.connect('/tmp/c.sqlite3'); s.backup(d)" \
  && docker compose -f /opt/takar/web/docker-compose.yml cp web:/tmp/c.sqlite3 ./landing-$(date +%F).sqlite3
```
