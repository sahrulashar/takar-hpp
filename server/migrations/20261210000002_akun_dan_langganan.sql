-- Fase 7: akun pengguna, sesi login, dan langganan Pro.
-- Satu pengguna memiliki tepat satu usaha. Menghapus usaha ikut menghapus pengguna & sesinya.

-- Pro aktif selama pro_sampai > waktu sekarang (UTC). NULL = paket gratis.
ALTER TABLE usaha ADD COLUMN pro_sampai DATETIME NULL;

CREATE TABLE pengguna (
    id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    usaha_id BIGINT NOT NULL,
    -- Disimpan huruf kecil; unik tanpa membedakan huruf besar/kecil.
    email VARCHAR(254) NOT NULL,
    -- Hash Argon2id format PHC ($argon2id$v=19$...). Kata sandi asli tidak pernah disimpan.
    hash_sandi VARCHAR(255) NOT NULL,
    -- Id acak untuk mengikat pembelian Google Play ke akun ini (obfuscatedAccountId).
    id_tagihan CHAR(32) NOT NULL,
    dibuat_pada DATETIME NOT NULL DEFAULT (UTC_TIMESTAMP()),
    UNIQUE KEY uk_pengguna_email (email),
    UNIQUE KEY uk_pengguna_usaha (usaha_id),
    UNIQUE KEY uk_pengguna_tagihan (id_tagihan),
    CONSTRAINT fk_pengguna_usaha FOREIGN KEY (usaha_id) REFERENCES usaha (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Token login. Yang disimpan hanya SHA-256 dari token; token asli hanya ada di HP pengguna.
CREATE TABLE sesi (
    id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    pengguna_id BIGINT NOT NULL,
    hash_token BINARY(32) NOT NULL,
    dibuat_pada DATETIME NOT NULL DEFAULT (UTC_TIMESTAMP()),
    kedaluwarsa DATETIME NOT NULL,
    UNIQUE KEY uk_sesi_token (hash_token),
    KEY idx_sesi_pengguna (pengguna_id),
    CONSTRAINT fk_sesi_pengguna FOREIGN KEY (pengguna_id) REFERENCES pengguna (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Pembelian langganan Google Play yang sudah diverifikasi server.
-- Satu token pembelian hanya bisa dipakai satu usaha (mencegah satu pembelian dipakai banyak akun).
CREATE TABLE langganan (
    id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    usaha_id BIGINT NOT NULL,
    produk VARCHAR(100) NOT NULL,
    hash_token BINARY(32) NOT NULL,
    -- Disimpan untuk memeriksa ulang perpanjangan ke Google Play.
    token_pembelian VARCHAR(1000) NOT NULL,
    berlaku_sampai DATETIME NOT NULL,
    status VARCHAR(50) NOT NULL,
    diperbarui_pada DATETIME NOT NULL DEFAULT (UTC_TIMESTAMP()),
    UNIQUE KEY uk_langganan_token (hash_token),
    KEY idx_langganan_usaha (usaha_id),
    CONSTRAINT fk_langganan_usaha FOREIGN KEY (usaha_id) REFERENCES usaha (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
