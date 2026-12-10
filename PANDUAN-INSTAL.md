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
- Lewat USB: pilih **Pakai bawaan** (`127.0.0.1:8080`).

Kalau muncul "Tidak bisa terhubung ke server", periksa:

- server masih berjalan,
- HP dan PC di Wi-Fi yang sama,
- aturan firewall sudah dibuat,
- IP PC tidak berubah (IP bisa berganti setelah router dinyalakan ulang).

## 5. Backup & pulihkan data

Di **Lainnya → Data & server**:

- **Backup data** membuat berkas `takar-cadangan-TANGGAL.json` berisi semua resep, bahan, riwayat harga, channel, dan pengaturan. Simpan ke Google Drive, atau kirim ke WhatsApp sendiri.
- **Pulihkan** memilih berkas cadangan lalu **mengganti semua data** dengan isinya. Aplikasi meminta konfirmasi dulu. Berkas yang rusak atau bukan cadangan Takar ditolak, dan data lama tetap utuh.

Cadangan juga bisa diambil langsung dari PC: buka `http://127.0.0.1:8080/api/cadangan` di browser, lalu simpan halamannya.

## 6. (Opsional) Kunci rilis sendiri

Tanpa pengaturan tambahan, APK rilis ditandatangani dengan kunci debug. Itu cukup untuk dipakai sendiri, tapi tidak bisa diunggah ke Play Store. Untuk membuat kunci sendiri:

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

### Langganan Google Play (saat aplikasi sudah di Play Store)

1. Play Console → **Monetisasi → Langganan**: buat produk `takar_pro` (paket dasar bulanan).
2. Google Cloud: buat **service account**, unduh kuncinya (JSON). Di Play Console →
   **Pengguna & izin**, undang email service account itu dengan izin *Lihat data keuangan*
   dan *Kelola pesanan & langganan*.
3. Isi di `server/.env` (atau `server/deploy/.env` untuk VPS):
   `TAKAR_PLAY_PAKET=id.takar.takar`, `TAKAR_PLAY_KUNCI=<path berkas JSON>`,
   `TAKAR_PRODUK_PRO=takar_pro`. **Jangan commit berkas kunci itu.**
4. Uji dengan akun *license tester* di Play Console (pembayaran tidak ditagih).

Alur keamanannya: aplikasi membeli lewat Google Play dengan id tagihan acak milik akun,
lalu mengirim token pembelian ke server. Server bertanya langsung ke Google, memastikan
pembelian aktif, produknya benar, dan memang dibuat dari akun yang sama. Setelah itu baru
Pro diberikan dan pembelian di-acknowledge. Satu pembelian tidak bisa dipakai akun lain.

## 9. Server di VPS (Docker)

Di `server/deploy/` ada `docker-compose.yml` (MySQL + server Takar + Caddy untuk HTTPS
otomatis). Hanya Caddy yang membuka port 80/443; MySQL tidak bisa diakses dari internet.

```powershell
cd server/deploy
copy .env.example .env   # isi domain & password acak yang panjang
docker compose up -d --build
```

Arahkan DNS domain (mis. `api.usahamu.id`) ke IP VPS dulu supaya sertifikat HTTPS terbit.
Di aplikasi: **Pengaturan → Alamat server** → `https://api.usahamu.id`.
