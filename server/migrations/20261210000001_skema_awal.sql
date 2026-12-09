-- Skema awal Takar (MySQL 8.0+).
-- Semua data terikat ke satu `usaha` supaya nanti bisa banyak pengguna (SaaS).
-- Uang = BIGINT rupiah bulat, jumlah = DECIMAL(18,4), persen = DECIMAL(7,4).
-- Collation utf8mb4_0900_ai_ci membuat nama unik tanpa membedakan huruf besar/kecil.

-- Satu baris per usaha, sekaligus menyimpan pengaturannya.
CREATE TABLE usaha (
    id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    nama_usaha VARCHAR(100) NOT NULL DEFAULT '',
    target_margin_persen DECIMAL(7,4) NOT NULL DEFAULT 40,
    pembulatan INT NOT NULL DEFAULT 500,
    biaya_tetap_bulanan BIGINT NOT NULL DEFAULT 0,
    onboarding_selesai BOOLEAN NOT NULL DEFAULT FALSE,
    dibuat_pada DATETIME NOT NULL DEFAULT (UTC_TIMESTAMP()),
    CONSTRAINT ck_usaha_margin CHECK (target_margin_persen BETWEEN 0 AND 95),
    CONSTRAINT ck_usaha_pembulatan CHECK (pembulatan IN (100, 500, 1000)),
    CONSTRAINT ck_usaha_biaya_tetap CHECK (biaya_tetap_bulanan >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE bahan (
    id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    usaha_id BIGINT NOT NULL,
    nama VARCHAR(100) NOT NULL,
    kategori VARCHAR(30) NOT NULL,
    harga_beli BIGINT NOT NULL,
    jumlah_beli DECIMAL(18,4) NOT NULL,
    satuan_beli VARCHAR(10) NOT NULL,
    nama_kemasan VARCHAR(50) NULL,
    susut_persen DECIMAL(7,4) NOT NULL DEFAULT 0,
    diperbarui_pada DATETIME NOT NULL DEFAULT (UTC_TIMESTAMP()),
    UNIQUE KEY uk_bahan_nama (usaha_id, nama),
    CONSTRAINT fk_bahan_usaha FOREIGN KEY (usaha_id) REFERENCES usaha (id) ON DELETE CASCADE,
    CONSTRAINT ck_bahan_harga CHECK (harga_beli > 0),
    CONSTRAINT ck_bahan_jumlah CHECK (jumlah_beli > 0),
    CONSTRAINT ck_bahan_susut CHECK (susut_persen BETWEEN 0 AND 90)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Setiap perubahan harga bahan menambah baris baru (data lama tidak dihapus).
CREATE TABLE riwayat_harga (
    id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    bahan_id BIGINT NOT NULL,
    harga_beli BIGINT NOT NULL,
    jumlah_beli DECIMAL(18,4) NOT NULL,
    satuan_beli VARCHAR(10) NOT NULL,
    tanggal DATETIME NOT NULL DEFAULT (UTC_TIMESTAMP()),
    KEY idx_riwayat_bahan_tanggal (bahan_id, tanggal),
    CONSTRAINT fk_riwayat_bahan FOREIGN KEY (bahan_id) REFERENCES bahan (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE resep (
    id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    usaha_id BIGINT NOT NULL,
    nama VARCHAR(100) NOT NULL,
    kategori VARCHAR(30) NOT NULL,
    hasil_jumlah DECIMAL(18,4) NOT NULL,
    hasil_satuan VARCHAR(30) NOT NULL,
    harga_jual BIGINT NULL,
    catatan TEXT NULL,
    diperbarui_pada DATETIME NOT NULL DEFAULT (UTC_TIMESTAMP()),
    UNIQUE KEY uk_resep_nama (usaha_id, nama),
    CONSTRAINT fk_resep_usaha FOREIGN KEY (usaha_id) REFERENCES usaha (id) ON DELETE CASCADE,
    CONSTRAINT ck_resep_hasil CHECK (hasil_jumlah > 0),
    CONSTRAINT ck_resep_harga CHECK (harga_jual IS NULL OR harga_jual > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Isi resep: tepat salah satu dari bahan_id / sub_resep_id terisi.
-- FK ke bahan & sub-resep tanpa ON DELETE: bahan/resep yang masih dipakai tidak bisa dihapus.
CREATE TABLE item_resep (
    id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    resep_id BIGINT NOT NULL,
    urutan INT NOT NULL DEFAULT 0,
    bahan_id BIGINT NULL,
    sub_resep_id BIGINT NULL,
    jumlah DECIMAL(18,4) NOT NULL,
    satuan VARCHAR(10) NOT NULL,
    KEY idx_item_resep (resep_id, urutan),
    CONSTRAINT fk_item_resep FOREIGN KEY (resep_id) REFERENCES resep (id) ON DELETE CASCADE,
    CONSTRAINT fk_item_bahan FOREIGN KEY (bahan_id) REFERENCES bahan (id),
    CONSTRAINT fk_item_sub_resep FOREIGN KEY (sub_resep_id) REFERENCES resep (id),
    CONSTRAINT ck_item_jumlah CHECK (jumlah > 0),
    CONSTRAINT ck_item_sumber CHECK ((bahan_id IS NULL) <> (sub_resep_id IS NULL))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE biaya_lain (
    id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    resep_id BIGINT NOT NULL,
    urutan INT NOT NULL DEFAULT 0,
    nama VARCHAR(100) NOT NULL,
    nominal BIGINT NOT NULL,
    basis ENUM('PER_BATCH', 'PER_PORSI') NOT NULL,
    KEY idx_biaya_resep (resep_id, urutan),
    CONSTRAINT fk_biaya_resep FOREIGN KEY (resep_id) REFERENCES resep (id) ON DELETE CASCADE,
    CONSTRAINT ck_biaya_nominal CHECK (nominal >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Komisi diisi pengguna sendiri; default 0 (angka komisi platform tidak di-hardcode).
CREATE TABLE channel_jual (
    id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    usaha_id BIGINT NOT NULL,
    nama VARCHAR(50) NOT NULL,
    komisi_persen DECIMAL(7,4) NOT NULL DEFAULT 0,
    urutan INT NOT NULL DEFAULT 0,
    -- Channel "Jual langsung" bawaan tidak bisa dihapus
    bawaan BOOLEAN NOT NULL DEFAULT FALSE,
    UNIQUE KEY uk_channel_nama (usaha_id, nama),
    CONSTRAINT fk_channel_usaha FOREIGN KEY (usaha_id) REFERENCES usaha (id) ON DELETE CASCADE,
    CONSTRAINT ck_channel_komisi CHECK (komisi_persen >= 0 AND komisi_persen < 100)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
