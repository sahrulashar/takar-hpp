# Panduan instal Takar di HP

Takar terdiri dari dua bagian:

- **Server** (Rust + MySQL), berjalan di PC. Semua data dan perhitungan ada di sini.
- **Aplikasi Android** (APK), dipasang di HP dan mengambil data dari server.

HP dan PC harus bisa saling terhubung: lewat **Wi-Fi yang sama**, atau lewat **kabel USB**.

---

## 1. Buat APK

Jalankan di folder `takar`:

```powershell
flutter build apk --release --split-per-abi
```

Build rilis **wajib** memakai kunci rilis (`android\key.properties`, lihat bagian 6); tanpa
itu build sengaja dihentikan. Untuk APK uji pribadi yang tidak dibagikan, izinkan kunci
debug secara sadar:

```powershell
$env:TAKAR_KUNCI_DEBUG="1"; flutter build apk --release --split-per-abi
```

Hasilnya ada di `build\app\outputs\flutter-apk\`:

| Berkas | Untuk |
|---|---|
| `app-arm64-v8a-release.apk` | **Hampir semua HP Android sekarang** (pilih ini dulu) |
| `app-armeabi-v7a-release.apk` | HP Android lama (32-bit) |
| `app-x86_64-release.apk` | Emulator di PC |

Kalau APK arm64 gagal dipasang ("Aplikasi tidak kompatibel"), pakai yang armeabi-v7a.

## 2. Jalankan server di PC

### Lewat Wi-Fi (HP tidak perlu dicolok)

1. Di `server\.env`, ubah alamat supaya server bisa diakses dari jaringan:

   ```
   TAKAR_ALAMAT=0.0.0.0:8080
   ```

2. Izinkan port 8080 di Windows Firewall (sekali saja, PowerShell **sebagai Administrator**):

   ```powershell
   New-NetFirewallRule -DisplayName "Takar server" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow -Profile Private
   ```

   Pastikan jaringan Wi-Fi di PC berjenis **Private** (Pengaturan → Jaringan & Internet → Wi-Fi → Properti).

3. Jalankan server:

   ```powershell
   cd server
   cargo run --release
   ```

4. Cari alamat IP PC. Lihat baris **IPv4 Address** pada adaptor Wi-Fi, misalnya `192.168.1.5`:

   ```powershell
   ipconfig
   ```

5. Cek dari browser HP: buka `http://192.168.1.5:8080/api/kesehatan`. Kalau muncul `{"status":"ok",...}`, server bisa dihubungi.

### Lewat kabel USB

Biarkan `TAKAR_ALAMAT=127.0.0.1:8080`, jalankan server, colokkan HP (USB debugging menyala), lalu:

```powershell
adb reverse tcp:8080 tcp:8080
```

Perintah ini harus diulang setiap kali HP dicolok ulang.

## 3. Pasang APK di HP

**Cara A, tanpa kabel:** kirim berkas APK ke HP (WhatsApp ke diri sendiri, Google Drive, atau kabel data), lalu ketuk berkasnya. Android akan meminta izin **"Instal aplikasi tidak dikenal"** untuk aplikasi yang membuka berkas itu (mis. File Manager). Izinkan, lalu ketuk **Instal**.

**Cara B, dengan kabel:**

```powershell
adb install -r build\app\outputs\flutter-apk\app-arm64-v8a-release.apk
```

Google Play Protect mungkin memberi peringatan karena aplikasi tidak berasal dari Play Store. Pilih **Tetap instal**.

## 4. Sambungkan aplikasi ke server

Buka Takar → **Lainnya** (ikon kotak di kanan bawah) → bagian **Data & server** → **Alamat server**.

- Lewat Wi-Fi: isi `192.168.1.5:8080` (ganti dengan IP PC kamu), lalu **Simpan**. Akan muncul pesan "Terhubung ke server".
- Lewat USB: isi `127.0.0.1:8080`.
- Server online: pilih **Pakai bawaan**. APK/AAB rilis otomatis memakai
  `https://takar.sahrulashar.site`; build debug (`flutter run`) memakai `127.0.0.1:8080`.

Kalau muncul "Tidak bisa terhubung ke server", periksa:

- server masih berjalan,
- HP dan PC di Wi-Fi yang sama,
- aturan firewall sudah dibuat,
- IP PC tidak berubah (IP bisa berganti setelah router dinyalakan ulang).

## 5. Backup & pulihkan data

Di **Lainnya → Data & server**:

- **Backup data** membuat berkas `takar-cadangan-TANGGAL.json` berisi semua resep, bahan, riwayat harga, channel, dan pengaturan. Simpan ke Google Drive, atau kirim ke WhatsApp sendiri.
- **Pulihkan** memilih berkas cadangan lalu **mengganti semua data** dengan isinya. Aplikasi meminta konfirmasi dulu. Berkas yang rusak atau bukan cadangan Takar ditolak, dan data lama tetap utuh.

Backup dan pulihkan dibatasi 30 kali per 10 menit per akun, dan berkas cadangan dibatasi
ukurannya (mis. maksimal 3.000 bahan dan 2.000 resep). Backup seluruh database server
dibahas di bagian 9.

## 6. Kunci rilis

Build rilis (APK dan AAB) ditolak jika kunci rilis belum diatur. Pengecualian hanya untuk
APK uji pribadi dengan `TAKAR_KUNCI_DEBUG=1` (lihat bagian 1); AAB untuk Play Store selalu
wajib kunci rilis. Untuk membuat kunci sendiri:

1. Buat keystore. Password dipilih sendiri dan **jangan sampai hilang**:

   ```powershell
   keytool -genkey -v -keystore $env:USERPROFILE\takar-rilis.jks -keyalg RSA -keysize 2048 -validity 10000 -alias takar
   ```

2. Buat berkas `android\key.properties`. Berkas ini otomatis diabaikan git, jadi jangan dibagikan:

   ```
   storeFile=C:/Users/NAMA/takar-rilis.jks
   storePassword=PASSWORD_KEYSTORE
   keyAlias=takar
   keyPassword=PASSWORD_KUNCI
   ```

3. Build ulang APK (langkah 1).

APK dengan kunci baru tidak bisa memperbarui APK lama yang memakai kunci debug. Hapus aplikasi lama dulu. Data tidak ikut hilang karena tersimpan di server.

## 7. Ikon & layar pembuka

Gambar ikon dibuat oleh `tool\buat_ikon.ps1`. Kalau gambarnya diubah, buat ulang ikon dan layar pembuka:

```powershell
powershell -ExecutionPolicy Bypass -File tool\buat_ikon.ps1
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

## 8. Akun, paket gratis & Pro (Fase 7)

Sejak Fase 7 semua data butuh login. Buka aplikasi → **Belum punya akun? Daftar gratis**.

- Kata sandi disimpan sebagai hash Argon2id di server; token login disimpan di penyimpanan
  aman HP (Android Keystore), tidak ikut backup Android.
- Paket gratis: maksimal **5 resep**, riwayat harga **30 hari**. Pro: resep tanpa batas,
  ekspor **kartu resep PDF**, riwayat harga lengkap. Batas ini dijaga di server.
- Aplikasi hanya mau memakai `http://` ke alamat jaringan sendiri (127.0.0.1, 192.168.x,
  10.x, nama `.lan`/`.local`). Server di internet wajib `https://`.

### Membuat akun dari PC (tanpa aplikasi)

```powershell
cargo run -- akun-baru emailmu@contoh.com 1
```

Kata sandi ditanya di terminal (tidak tampil saat diketik). Angka `1` opsional:
langsung memindahkan data usaha #1 ke akun baru itu.

### Memindahkan data lama ke akunmu

Data sebelum Fase 7 ada di usaha #1. Setelah daftar di HP, jalankan di folder `server`:

```powershell
cargo run -- tautkan emailmu@contoh.com 1
```

Usaha kosong milik akun baru dihapus, lalu akunmu memakai data lama. Tarik ke bawah
(refresh) di aplikasi.

### Mengisi data contoh

```powershell
cargo run -- contoh emailmu@contoh.com
```

Menambah 16 bahan (beberapa harganya naik) dan 5 resep contoh: nasi ayam geprek,
es kopi susu, kastengel, brownies, dan sub-resep sambal bawang. Statusnya sengaja
dibuat beragam (aman, tipis, rugi). Bahan/resep yang namanya sudah ada dilewati,
jadi aman dijalankan ulang. Biaya tetap diisi Rp1.500.000/bulan hanya jika masih
di bawah Rp100.000. Akun gratis maksimal 5 resep, jadi beri Pro dulu kalau perlu.

### Memberi / mencabut Pro manual (tanpa Google Play)

```powershell
cargo run -- pro emailmu@contoh.com 30
```

`0` hari = cabut Pro. Perintah ini hanya bisa dijalankan di server, tidak ada lewat API.

### Lupa kata sandi & verifikasi email

- Di halaman masuk ada **Lupa kata sandi?**. Kode 6 angka dikirim ke email, berlaku
  15 menit, hangus setelah 5 kali salah, dan baru boleh diminta lagi setelah 60 detik.
  Setelah sandi diganti, semua HP yang masih masuk otomatis dikeluarkan.
- Akun baru otomatis dikirimi kode verifikasi. Selama belum diverifikasi, Pengaturan
  menampilkan baris **Verifikasi email**.
- **Tanpa layanan email** (bawaan di PC), email tidak benar-benar dikirim: kodenya
  hanya ditulis di log server (baris `EMAIL (belum dikirim ...)`).
- **Supaya email terkirim sungguhan**: daftar di https://resend.com (gratis 3.000
  email/bulan), verifikasi domain `sahrulashar.site` di menu *Domains* (tambahkan
  record DNS yang diminta di Cloudflare), buat API key, lalu isi di `.env` server:

  ```
  TAKAR_RESEND_KUNCI=re_xxxxxxxx
  TAKAR_EMAIL_DARI=Takar <noreply@sahrulashar.site>
  ```

  dan jalankan ulang server (di VPS: `docker compose up -d`).

### Halaman admin & pantauan galat

Jadikan akunmu admin (sekali saja, di server):

```powershell
.\target\debug\takar_server.exe admin emailmu@contoh.com
.\target\debug\takar_server.exe admin-2fa emailmu@contoh.com
```

**2FA wajib untuk admin.** Perintah `admin-2fa` menampilkan kunci (dan alamat `otpauth://`
untuk QR). Masukkan ke aplikasi authenticator (Google Authenticator, Aegis, 2FAS). Setiap
kali membuka halaman admin, web admin dan aplikasi meminta kode 6 angka; sekali benar,
sesi itu terbuka 12 jam. Kode tidak bisa dipakai dua kali. HP authenticator hilang?
Jalankan `admin-2fa emailmu@contoh.com` lagi untuk membuat kunci baru (kunci lama
langsung tidak berlaku), atau `admin-2fa emailmu@contoh.com hapus` untuk mengunci
halaman admin sama sekali.

Lalu buka **web admin** di browser PC dan masuk dengan email & sandi akun itu:

- di PC ini: http://127.0.0.1:8080/admin
- setelah server online: https://takar.sahrulashar.site/admin

Menu yang sama juga ada di aplikasi: **Pengaturan → Admin** (tutup-buka aplikasi dulu
jika menunya belum muncul). Akun yang bukan admin ditolak di halaman masuk web admin. Cabut dengan `admin emailmu@contoh.com cabut`. Akun bukan admin tidak melihat
menunya, dan server menjawab 404 untuk semua alamat admin.

- **Pengguna**: ringkasan (jumlah pengguna, Pro aktif, crash 24 jam), cari email/nama
  usaha, lalu bantu pengguna: beri/cabut Pro, kirim kode reset sandi ke emailnya (kamu
  tidak melihat kodenya), atau keluarkan dari semua HP (mis. HP hilang).
- **Galat**: crash di HP pengguna dan galat 500 server, lengkap dengan stack trace /
  penyebab teknisnya. Disimpan 30 hari. Galat jaringan biasa tidak dilaporkan.
- **Jejak**: setiap tindakan admin tercatat (siapa, ke siapa, kapan).

**Pantauan server mati** (setelah server online): daftar gratis di UptimeRobot atau
Better Stack, buat monitor HTTP ke `https://takar.sahrulashar.site/api/kesehatan` tiap
5 menit, dengan notifikasi ke email/Telegram. Alamat ini ikut memeriksa database.

### Langganan Google Play: Pro aktif otomatis setelah bayar

Begitu user membayar, Pro aktif sendiri tanpa web admin: aplikasi dan Google sama-sama
memberi tahu server, lalu server memastikan langsung ke Google. Langkah sekali saja:

**A. Play Console**

1. Siapkan **profil pembayaran (merchant)** di Play Console → *Setelan → Profil pembayaran*.
2. Unggah AAB rilis ke jalur **Pengujian internal** dulu (produk langganan baru bisa dibuat
   setelah ada AAB yang memakai Billing):

   ```powershell
   flutter build appbundle --release
   ```

   Build rilis otomatis memakai server `https://takar.sahrulashar.site`.
3. *Monetisasi → Produk → Langganan*: buat produk `takar_pro`, lalu paket dasar bulanan
   (perpanjangan otomatis) dengan harga rupiah. Aktifkan.
4. *Setelan → Pengujian lisensi*: tambahkan email Google kamu sebagai **license tester**
   (pembayaran uji tidak ditagih, langganan "bulanan" diperpanjang tiap beberapa menit).

**B. Google Cloud (kunci server)**

1. Di [console.cloud.google.com](https://console.cloud.google.com), pakai project yang
   tertaut ke Play Console. Aktifkan **Google Play Android Developer API**.
2. *IAM → Service accounts*: buat service account, lalu *Keys → Add key → JSON*. Unduh.
3. Play Console → *Pengguna & izin* → undang email service account itu, izin aplikasi
   Takar: *Lihat data keuangan* dan *Kelola pesanan & langganan*.
4. Salin berkas JSON ke VPS: `server/deploy/rahasia/play.json` lalu
   `chmod 644 rahasia/play.json` (server berjalan sebagai user non-root dan harus bisa
   membacanya). **Jangan commit berkas ini.**

**C. Notifikasi langsung dari Google (RTDN)**

Tanpa ini, pembayaran tertunda (mis. bayar di Alfamart/Indomaret) dan perpanjangan
bulanan baru tercatat saat user membuka aplikasi. Dengan ini, Pro aktif / diperpanjang /
dicabut seketika, dan pembelian dikonfirmasi ke Google sebelum batas 3 hari (lewat dari
itu Google otomatis mengembalikan dana).

1. Buat rahasia acak di VPS: `openssl rand -hex 24`.
2. Google Cloud → *Pub/Sub → Topics*: buat topic `takar-rtdn`. Di topic itu, *Permissions*
   → tambahkan `google-play-developer-notifications@system.gserviceaccount.com` dengan
   peran **Pub/Sub Publisher**.
3. Di topic itu buat **subscription** jenis **Push**, endpoint:
   `https://takar.sahrulashar.site/api/langganan/rtdn?kunci=RAHASIA_TADI`
4. Play Console → *Monetisasi → Penyiapan monetisasi → Notifikasi real-time developer*:
   isi nama topic lengkap (`projects/ID_PROJECT/topics/takar-rtdn`), simpan, lalu klik
   **Kirim notifikasi uji**. Di log server (`docker compose logs takar`) harus muncul
   `RTDN: notifikasi uji`.

**D. Isi `server/deploy/.env` lalu `docker compose up -d`**

```
TAKAR_PLAY_PAKET=id.takar.takar
TAKAR_PLAY_KUNCI=/rahasia/play.json
TAKAR_PRODUK_PRO=takar_pro
TAKAR_PLAY_RTDN_KUNCI=RAHASIA_TADI
```

Log server harus menulis `Pembayaran Google Play aktif untuk id.takar.takar`.

**E. Uji ujung ke ujung** (pakai akun license tester, aplikasi dipasang dari jalur
pengujian internal di Play Store, bukan APK manual): daftar akun → **Takar Pro** →
berlangganan → Pro aktif. Lalu batalkan di Play Store → setelah masa uji habis, Pro
tercabut sendiri.

Catatan:

- Google Play Billing **hanya jalan untuk aplikasi yang dipasang dari Play Store**. APK yang
  dipasang manual tetap bisa dipakai gratis, dan Pro-nya diberi lewat `pro <email> <hari>`.
- Jika user berlangganan lalu login di HP lain dengan akun Takar yang sama, tombol
  **Pulihkan pembelian** di halaman Pro mengaktifkannya lagi.

Alur keamanannya: aplikasi membeli lewat Google Play dengan id tagihan acak milik akun,
lalu mengirim token pembelian ke server. Server bertanya langsung ke Google, memastikan
pembelian aktif, produknya benar, dan memang dibuat dari akun yang sama. Setelah itu baru
Pro diberikan dan pembelian di-acknowledge. Satu pembelian tidak bisa dipakai akun lain.
Notifikasi RTDN hanya pemicu: isinya tidak dipercaya, status tetap ditanyakan ke Google.

**Refund & chargeback**: setiap jam server membaca daftar pembelian yang dibatalkan
(Voided Purchases API) lalu menanyakan ulang statusnya ke Google. Jika langganan sudah
tidak aktif, Pro dari Google Play dicabut. Pro yang diberikan admin disimpan terpisah,
jadi tidak ikut tercabut (dan `pro <email> 0` hanya mencabut Pro dari admin).

## 9. Server di VPS (Docker)

Di `server/deploy/` ada `docker-compose.yml`: MySQL + server Takar. Tidak ada port yang
dibuka ke internet; MySQL & server hanya bisa diakses di jaringan internal Docker.

### Pasang / perbarui di VPS

Kode ada di `/opt/takar/server` (tanpa `.env`, disalin dari PC). Di VPS:

```bash
cd /opt/takar/server/deploy
cp .env.example .env      # sekali saja; isi password acak: openssl rand -hex 24
docker compose up -d --build
docker compose logs -f takar   # lihat log, Ctrl+C untuk keluar
```

Database ada di volume Docker `deploy_mysql-data` (tidak hilang saat container dibuat ulang).

### Backup database otomatis

Container `cadangan-db` membuat `takar-TANGGAL.sql.gz` di `server/deploy/cadangan-db/`
saat start dan setiap hari pukul `CADANGAN_JAM` UTC (bawaan 19 = 02:00 WIB). Berkas
lebih tua dari `CADANGAN_SIMPAN_HARI` hari (bawaan 14) dihapus otomatis.

```bash
docker compose logs cadangan-db        # cek backup terakhir berhasil
ls -lh cadangan-db/
```

**Salin ke luar VPS secara rutin.** Backup yang hanya ada di VPS ikut hilang jika VPS
rusak. Contoh dari PC (PowerShell), seminggu sekali:

```powershell
scp -r user@ip-vps:/opt/takar/server/deploy/cadangan-db D:\takar-backup\
```

Atau pasang `rclone` di VPS dan kirim ke Google Drive lewat cron. Berkas backup berisi
data semua pengguna: simpan di tempat yang aman.

Pulihkan (HATI-HATI: menimpa seluruh isi database):

```bash
gunzip -c cadangan-db/takar-20261210-190000.sql.gz | \
  docker compose exec -T mysql sh -c 'mysql -u takar -p"$MYSQL_PASSWORD" takar'
```

Uji pemulihan sesekali ke database lain, supaya yakin backup-nya benar-benar bisa dipakai.

### Halaman publik (wajib untuk Google Play)

Server menyajikan:

- `https://takar.sahrulashar.site/privasi`: Kebijakan Privasi
- `https://takar.sahrulashar.site/syarat`: Syarat Layanan
- `https://takar.sahrulashar.site/hapus-akun`: hapus akun lewat web (email + sandi)

Isi `TAKAR_PENGELOLA` (nama pengelola resmi), `TAKAR_KONTAK` (email yang benar-benar
dibaca), dan `TAKAR_BERLAKU` di `deploy/.env`, lalu `docker compose up -d`. Teksnya ada di
`server/web/` dan **masih draf**: baca dan sesuaikan dengan kondisi usahamu (sebaiknya
dicek orang yang paham hukum). Di Play Console, isi alamat `/privasi` di *Kebijakan privasi*
dan `/hapus-akun` di *Keamanan data → Penghapusan akun*. Di aplikasi, tautannya ada di
halaman daftar dan di **Pengaturan → Akun**.

### HTTPS lewat Cloudflare Tunnel (cara yang dipakai sekarang)

Port 80/443 VPS sudah dipakai aplikasi lain, jadi Takar lewat Cloudflare Tunnel:

1. Sambungkan container cloudflared ke jaringan Takar (ulangi jika container
   cloudflared dibuat ulang):
   ```bash
   docker network connect takar_tunnel sahrul_portfolio_tunnel
   ```
2. Di Cloudflare: **Zero Trust → Networks → Tunnels →** tunnel portfolio **→ Public
   Hostnames → Add**: subdomain `takar`, domain `sahrulashar.site`, service
   `HTTP` → `takar-api:8080`.
   `TAKAR_PROXY=cloudflare` (bawaan) membuat server membaca IP asli pengguna dari header
   `CF-Connecting-IP` untuk pembatas percobaan masuk. Jika memakai Caddy, isi `TAKAR_PROXY=1`.
3. Di aplikasi: **Pengaturan → Alamat server** (atau tautan "Server" di halaman masuk)
   → `https://takar.sahrulashar.site`.

### HTTPS lewat Caddy (jika port 80/443 kosong)

Isi `TAKAR_DOMAIN` di `.env`, arahkan DNS domain itu ke IP VPS, lalu
`docker compose --profile caddy up -d --build`.

### Perintah admin di VPS

```bash
docker compose exec takar takar_server pro emailmu@contoh.com 30
docker compose exec takar takar_server contoh emailmu@contoh.com
```
