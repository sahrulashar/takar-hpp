-- 2FA (TOTP, aplikasi authenticator) wajib untuk admin.
-- Rahasia dibuat lewat perintah server `takar_server admin-2fa <email>`.

-- Rahasia TOTP 160 bit. NULL = 2FA belum diaktifkan (admin belum bisa membuka halaman admin).
ALTER TABLE pengguna ADD COLUMN totp_rahasia VARBINARY(20) NULL;
-- Langkah waktu (30 detik) kode terakhir yang dipakai: kode yang sama tidak bisa dipakai ulang.
ALTER TABLE pengguna ADD COLUMN totp_langkah_terakhir BIGINT NULL;

-- Sesi login ini sudah lolos 2FA admin sampai waktu ini (UTC).
ALTER TABLE sesi ADD COLUMN admin_sampai DATETIME NULL;
