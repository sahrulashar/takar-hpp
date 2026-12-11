# Ganti domain Takar

Panduan saat domain lama (mis. `sahrulashar.site`) tidak diperpanjang dan diganti domain baru
(contoh di bawah: `domainbaru.com`, alamat server `takar.domainbaru.com`).

**Yang terikat ke domain hanya dua hal:** alamat Cloudflare Tunnel (public hostname) dan
alamat server bawaan di aplikasi Android (`lib/core/api_client.dart`). Server, database, dan
data pengguna **tidak berubah sama sekali**: tidak perlu migrasi data.

> ⚠️ Kalau domain lama sudah mati sebelum aplikasi versi baru terpasang di HP pengguna,
> aplikasi mereka tidak bisa tersambung. Pengguna bisa menyambung manual lewat
> **⚙ Pengaturan → Alamat server** (atau "Ganti alamat server" di halaman masuk),
> tapi jauh lebih aman jika domain baru disiapkan **sebelum** domain lama habis.

## 1. Pasang domain baru di Cloudflare

1. Beli domain (Niagahoster, Rumahweb, Namecheap, dll.).
2. Cloudflare dashboard → **Add a domain** → masukkan `domainbaru.com` → paket **Free**.
3. Cloudflare memberi **2 nameserver** (mis. `xxx.ns.cloudflare.com`). Ganti nameserver domain
   di tempat membeli domain dengan dua nameserver itu.
4. Tunggu status domain di Cloudflare jadi **Active** (biasanya 10 menit – beberapa jam).

## 2. Arahkan tunnel ke domain baru

Tunnel dan container di VPS **tidak perlu diubah**. Cukup tambah alamat baru:

1. Cloudflare → **Zero Trust → Networks → Tunnels** → tunnel yang dipakai Takar
   (di VPS: tunnel *portfolio*) → **Public Hostname / Published application routes → Add**.
2. Isi: Subdomain `takar`, Domain `domainbaru.com`, Service `HTTP` → `takar-api:8080`
   (di VPS; untuk Docker di PC: `takar:8080`).
3. Simpan, lalu cek di browser: `https://takar.domainbaru.com/api/kesehatan` →
   `{"database":"ok","status":"ok"}`.

Alamat lama dan baru boleh jalan bersamaan sampai domain lama habis: pengguna lama tetap
tersambung sambil menunggu update aplikasi.

## 3. Update aplikasi Android

1. Ganti alamat bawaan di `lib/core/api_client.dart`:

   ```dart
   const String alamatProduksi = 'https://takar.domainbaru.com';
   ```

   (Atau tanpa ubah kode: build dengan `--dart-define=API_URL=https://takar.domainbaru.com`.)
2. Naikkan `version` di `pubspec.yaml` (mis. `1.0.1+2002`), build, lalu unggah ke Google Play
   (lihat PANDUAN-INSTAL.md bagian build rilis).
3. Pengguna yang **sudah mengisi alamat manual** di Pengaturan tetap memakai alamat itu:
   minta mereka mengganti, atau ketuk "Pakai bawaan" di dialog Alamat server.

## 4. Hal lain yang ikut diganti (jika sudah dipakai)

| Di mana | Ganti jadi |
|---|---|
| Google Play Console → App content → **Privacy policy** | `https://takar.domainbaru.com/privasi` |
| Google Play Console → **Data deletion** (hapus akun) | `https://takar.domainbaru.com/hapus-akun` |
| Google Cloud Pub/Sub → push subscription RTDN | `https://takar.domainbaru.com/api/langganan/rtdn?kunci=…` (kunci sama) |
| Resend → **Domains** → tambah & verifikasi `domainbaru.com` | lalu `.env` VPS: `TAKAR_EMAIL_DARI=Takar <noreply@domainbaru.com>` |
| `.env` VPS (hanya mode Caddy) | `TAKAR_DOMAIN=takar.domainbaru.com` |
| Monitor uptime (Better Stack, dll.) | `https://takar.domainbaru.com/api/kesehatan` |

Setelah mengubah `.env` di VPS:

```bash
cd /opt/takar/server/deploy && docker compose up -d
```

## 5. Kalau belum punya domain sama sekali (sementara)

Untuk uji coba/demo tanpa domain, pakai tunnel cepat Cloudflare (alamat acak
`*.trycloudflare.com`, berganti tiap tunnel dinyalakan ulang), lalu isi alamatnya di
aplikasi lewat **Alamat server**. Di VPS:

```bash
docker run -d --name takar-tunnel-cepat --network takar_tunnel --restart unless-stopped \
  cloudflare/cloudflared:latest tunnel --no-autoupdate --url http://takar-api:8080
docker logs takar-tunnel-cepat 2>&1 | grep trycloudflare
```

Jangan dipakai untuk aplikasi yang sudah di Google Play: alamatnya tidak tetap.
Matikan dengan `docker rm -f takar-tunnel-cepat`.
