-- Lupa kata sandi & verifikasi email: kode 6 angka yang dikirim lewat email.

-- NULL = email belum diverifikasi.
ALTER TABLE pengguna ADD COLUMN email_terverifikasi_pada DATETIME NULL;

-- Paling banyak satu kode aktif per pengguna per tujuan; meminta kode baru menimpa yang lama.
-- Yang disimpan hanya SHA-256 dari kode; kode asli hanya ada di email pengguna.
CREATE TABLE kode_email (
    pengguna_id BIGINT NOT NULL,
    -- 'RESET' (lupa kata sandi) atau 'VERIFIKASI' (verifikasi email)
    tujuan VARCHAR(12) NOT NULL,
    hash_kode BINARY(32) NOT NULL,
    -- Jumlah tebakan salah; kode hangus setelah batas tercapai.
    percobaan INT NOT NULL DEFAULT 0,
    dibuat_pada DATETIME NOT NULL DEFAULT (UTC_TIMESTAMP()),
    kedaluwarsa DATETIME NOT NULL,
    PRIMARY KEY (pengguna_id, tujuan),
    CONSTRAINT fk_kode_pengguna FOREIGN KEY (pengguna_id) REFERENCES pengguna (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
