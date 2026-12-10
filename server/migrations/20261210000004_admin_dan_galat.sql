-- Pantauan galat (crash aplikasi & galat 5xx server) dan halaman admin.

-- Admin hanya bisa diberikan lewat perintah server (`takar_server admin <email>`).
ALTER TABLE pengguna ADD COLUMN admin TINYINT(1) NOT NULL DEFAULT 0;
-- Diisi setiap kali berhasil masuk (bukan tiap permintaan, supaya murah).
ALTER TABLE pengguna ADD COLUMN terakhir_masuk DATETIME NULL;

-- Laporan galat. Disimpan paling lama 30 hari.
CREATE TABLE laporan_galat (
    id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    -- 'APP' (crash di HP) atau 'SERVER' (respons 5xx)
    sumber VARCHAR(10) NOT NULL,
    pesan VARCHAR(500) NOT NULL,
    -- Stack trace (APP) atau detail galat internal (SERVER).
    rincian TEXT NULL,
    -- Rute API (SERVER) atau halaman aplikasi (APP).
    lokasi VARCHAR(200) NULL,
    versi_app VARCHAR(40) NULL,
    platform VARCHAR(40) NULL,
    pengguna_id BIGINT NULL,
    dibuat_pada DATETIME NOT NULL DEFAULT (UTC_TIMESTAMP()),
    KEY idx_galat_waktu (dibuat_pada),
    CONSTRAINT fk_galat_pengguna FOREIGN KEY (pengguna_id) REFERENCES pengguna (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Jejak tindakan admin (beri Pro, keluarkan sesi, kirim kode reset, ...).
CREATE TABLE log_admin (
    id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    admin_id BIGINT NULL,
    aksi VARCHAR(40) NOT NULL,
    -- Email disalin supaya jejak tetap terbaca walau akun target sudah dihapus.
    target_email VARCHAR(254) NOT NULL,
    rincian VARCHAR(200) NOT NULL DEFAULT '',
    dibuat_pada DATETIME NOT NULL DEFAULT (UTC_TIMESTAMP()),
    KEY idx_log_waktu (dibuat_pada),
    CONSTRAINT fk_log_admin FOREIGN KEY (admin_id) REFERENCES pengguna (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
