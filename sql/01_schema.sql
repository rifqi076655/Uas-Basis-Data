-- ============================================================================
-- 01_schema.sql — DDL Lengkap Database db_antarrasa (AntarRasa)
-- Proyek UAS Sistem Basis Data (GA07303) - Kelompok AntarRasa
-- Anggota: Rifqi Maulana Ilyas (2407028) & Viliora Melan A (2407017)
-- Kompatibel: MariaDB 10.4+ (XAMPP) & MySQL 8.0+ (InnoDB, utf8mb4)
-- Catatan: Untuk MySQL 8.0 ketat, ubah DEFAULT CURRENT_DATE menjadi
--          DEFAULT (CURRENT_DATE).
-- ============================================================================

CREATE DATABASE IF NOT EXISTS db_antarrasa
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE db_antarrasa;

SET FOREIGN_KEY_CHECKS = 0;

DROP TABLE IF EXISTS log_status_pesanan;
DROP TABLE IF EXISTS pembayaran;
DROP TABLE IF EXISTS detail_pesanan;
DROP TABLE IF EXISTS pesanan;
DROP TABLE IF EXISTS promo;
DROP TABLE IF EXISTS driver;
DROP TABLE IF EXISTS menu;
DROP TABLE IF EXISTS kategori_menu;
DROP TABLE IF EXISTS merchant_telepon;
DROP TABLE IF EXISTS merchant;
DROP TABLE IF EXISTS alamat_pelanggan;
DROP TABLE IF EXISTS pelanggan;

SET FOREIGN_KEY_CHECKS = 1;

-- 1. Tabel pelanggan (entitas kuat)
CREATE TABLE pelanggan (
  id_pelanggan  INT          NOT NULL AUTO_INCREMENT,
  nama_lengkap  VARCHAR(100) NOT NULL,
  email         VARCHAR(120) NOT NULL,
  no_hp         VARCHAR(20)  NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  tgl_daftar    DATE         NOT NULL DEFAULT CURRENT_DATE,
  status_akun   ENUM('AKTIF','NONAKTIF') NOT NULL DEFAULT 'AKTIF',
  CONSTRAINT pk_pelanggan PRIMARY KEY (id_pelanggan),
  CONSTRAINT uq_pelanggan_email UNIQUE (email),
  CONSTRAINT uq_pelanggan_no_hp UNIQUE (no_hp),
  CONSTRAINT chk_pelanggan_email CHECK (email LIKE '%@%.%'),
  CONSTRAINT chk_pelanggan_no_hp CHECK (CHAR_LENGTH(no_hp) >= 10)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Master akun pelanggan AntarRasa';

-- 2. Tabel alamat_pelanggan (entitas lemah dari pelanggan)
CREATE TABLE alamat_pelanggan (
  id_pelanggan    INT          NOT NULL,
  no_urut_alamat  SMALLINT     NOT NULL,
  label_alamat    VARCHAR(30)  NOT NULL,
  alamat_lengkap  VARCHAR(255) NOT NULL,
  kelurahan       VARCHAR(80)  NOT NULL,
  kecamatan       VARCHAR(80)  NOT NULL,
  kode_pos        CHAR(5)      NOT NULL,
  catatan_patokan VARCHAR(150) NULL,
  is_utama        TINYINT(1)   NOT NULL DEFAULT 0,
  CONSTRAINT pk_alamat_pelanggan PRIMARY KEY (id_pelanggan, no_urut_alamat),
  CONSTRAINT fk_alamat_pelanggan FOREIGN KEY (id_pelanggan)
    REFERENCES pelanggan (id_pelanggan)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT chk_alamat_no_urut CHECK (no_urut_alamat > 0),
  CONSTRAINT chk_alamat_kode_pos CHECK (CHAR_LENGTH(kode_pos) = 5),
  CONSTRAINT chk_alamat_utama CHECK (is_utama IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Entitas lemah: daftar alamat pengiriman milik pelanggan';

-- 3. Tabel merchant (entitas kuat)
CREATE TABLE merchant (
  id_merchant   INT          NOT NULL AUTO_INCREMENT,
  nama_merchant VARCHAR(120) NOT NULL,
  alamat_jalan  VARCHAR(200) NOT NULL,
  kecamatan     VARCHAR(80)  NOT NULL,
  kode_pos      CHAR(5)      NOT NULL,
  jam_buka      TIME         NOT NULL DEFAULT '08:00:00',
  jam_tutup     TIME         NOT NULL DEFAULT '21:00:00',
  rating_rata   DECIMAL(3,2) NOT NULL DEFAULT 0.00,
  status_buka   ENUM('BUKA','TUTUP','SUSPEND') NOT NULL DEFAULT 'BUKA',
  tgl_gabung    DATE         NOT NULL DEFAULT CURRENT_DATE,
  CONSTRAINT pk_merchant PRIMARY KEY (id_merchant),
  CONSTRAINT chk_merchant_kode_pos CHECK (CHAR_LENGTH(kode_pos) = 5),
  CONSTRAINT chk_merchant_jam CHECK (jam_tutup > jam_buka),
  CONSTRAINT chk_merchant_rating CHECK (rating_rata >= 0.00 AND rating_rata <= 5.00)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Master mitra rumah makan dan UMKM kuliner';

-- 4. Tabel merchant_telepon (hasil normalisasi atribut multivalued)
CREATE TABLE merchant_telepon (
  id_merchant  INT         NOT NULL,
  no_telepon   VARCHAR(20) NOT NULL,
  jenis_kontak ENUM('KASIR','WHATSAPP','ADMIN','CABANG') NOT NULL DEFAULT 'KASIR',
  CONSTRAINT pk_merchant_telepon PRIMARY KEY (id_merchant, no_telepon),
  CONSTRAINT fk_merchant_telp_merchant FOREIGN KEY (id_merchant)
    REFERENCES merchant (id_merchant)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT chk_merchant_telp_len CHECK (CHAR_LENGTH(no_telepon) >= 8)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Normalisasi atribut multivalued nomor telepon merchant';

-- 5. Tabel kategori_menu (entitas kuat)
CREATE TABLE kategori_menu (
  id_kategori   INT          NOT NULL AUTO_INCREMENT,
  nama_kategori VARCHAR(60)  NOT NULL,
  deskripsi     VARCHAR(200) NULL,
  CONSTRAINT pk_kategori_menu PRIMARY KEY (id_kategori),
  CONSTRAINT uq_kategori_nama UNIQUE (nama_kategori)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Master kategori makanan dan minuman';

-- 6. Tabel menu (entitas kuat)
CREATE TABLE menu (
  id_menu     INT           NOT NULL AUTO_INCREMENT,
  id_merchant INT           NOT NULL,
  id_kategori INT           NOT NULL,
  nama_menu   VARCHAR(120)  NOT NULL,
  deskripsi   VARCHAR(255)  NULL,
  harga       DECIMAL(12,2) NOT NULL,
  stok        INT           NOT NULL DEFAULT 0,
  status_menu ENUM('TERSEDIA','HABIS','NONAKTIF') NOT NULL DEFAULT 'TERSEDIA',
  CONSTRAINT pk_menu PRIMARY KEY (id_menu),
  CONSTRAINT uq_menu_merchant_nama UNIQUE (id_merchant, nama_menu),
  CONSTRAINT fk_menu_merchant FOREIGN KEY (id_merchant)
    REFERENCES merchant (id_merchant)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_menu_kategori FOREIGN KEY (id_kategori)
    REFERENCES kategori_menu (id_kategori)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_menu_harga CHECK (harga > 0),
  CONSTRAINT chk_menu_stok CHECK (stok >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Katalog menu makanan dan minuman per merchant';

-- 7. Tabel driver (entitas kuat dengan self-relationship mentor)
CREATE TABLE driver (
  id_driver        INT          NOT NULL AUTO_INCREMENT,
  id_driver_mentor INT          NULL,
  nama_driver      VARCHAR(100) NOT NULL,
  no_hp            VARCHAR(20)  NOT NULL,
  plat_nomor       VARCHAR(15)  NOT NULL,
  jenis_kendaraan  ENUM('MOTOR','SEPEDA_LISTRIK','MOBIL') NOT NULL DEFAULT 'MOTOR',
  status_driver    ENUM('TERSEDIA','MENGANTAR','OFFLINE') NOT NULL DEFAULT 'TERSEDIA',
  rating_rata      DECIMAL(3,2) NOT NULL DEFAULT 5.00,
  tgl_gabung       DATE         NOT NULL DEFAULT CURRENT_DATE,
  CONSTRAINT pk_driver PRIMARY KEY (id_driver),
  CONSTRAINT uq_driver_no_hp UNIQUE (no_hp),
  CONSTRAINT uq_driver_plat UNIQUE (plat_nomor),
  CONSTRAINT fk_driver_mentor FOREIGN KEY (id_driver_mentor)
    REFERENCES driver (id_driver)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT chk_driver_rating CHECK (rating_rata >= 0.00 AND rating_rata <= 5.00),
  CONSTRAINT chk_driver_no_hp CHECK (CHAR_LENGTH(no_hp) >= 10)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Master kurir/driver pengantar dengan relasi mentor senior-junior';

-- 8. Tabel promo (entitas kuat)
CREATE TABLE promo (
  id_promo     INT           NOT NULL AUTO_INCREMENT,
  kode_promo   VARCHAR(30)   NOT NULL,
  nama_promo   VARCHAR(100)  NOT NULL,
  tipe_diskon  ENUM('PERSEN','NOMINAL') NOT NULL,
  nilai_promo  DECIMAL(12,2) NOT NULL,
  min_belanja  DECIMAL(12,2) NOT NULL DEFAULT 0.00,
  maks_diskon  DECIMAL(12,2) NOT NULL,
  kuota        INT           NOT NULL DEFAULT 100,
  tgl_mulai    DATE          NOT NULL,
  tgl_selesai  DATE          NOT NULL,
  status_promo ENUM('AKTIF','NONAKTIF') NOT NULL DEFAULT 'AKTIF',
  CONSTRAINT pk_promo PRIMARY KEY (id_promo),
  CONSTRAINT uq_promo_kode UNIQUE (kode_promo),
  CONSTRAINT chk_promo_nilai CHECK (nilai_promo > 0),
  CONSTRAINT chk_promo_persen CHECK (tipe_diskon <> 'PERSEN' OR nilai_promo <= 100),
  CONSTRAINT chk_promo_min CHECK (min_belanja >= 0),
  CONSTRAINT chk_promo_maks CHECK (maks_diskon > 0),
  CONSTRAINT chk_promo_kuota CHECK (kuota >= 0),
  CONSTRAINT chk_promo_tanggal CHECK (tgl_selesai >= tgl_mulai)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Master kode voucher dan promo diskon';

-- 9. Tabel pesanan (transaksi utama; atribut turunan total_bayar)
CREATE TABLE pesanan (
  id_pesanan      INT           NOT NULL AUTO_INCREMENT,
  kode_pesanan    VARCHAR(25)   NOT NULL,
  id_pelanggan    INT           NOT NULL,
  no_urut_alamat  SMALLINT      NOT NULL,
  id_merchant     INT           NOT NULL,
  id_driver       INT           NULL,
  id_promo        INT           NULL,
  waktu_pesan     DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
  waktu_selesai   DATETIME      NULL,
  jarak_km        DECIMAL(5,2)  NOT NULL DEFAULT 1.00,
  subtotal        DECIMAL(12,2) NOT NULL DEFAULT 0.00,
  nilai_diskon    DECIMAL(12,2) NOT NULL DEFAULT 0.00,
  ongkos_kirim    DECIMAL(12,2) NOT NULL DEFAULT 8000.00,
  total_bayar     DECIMAL(12,2) GENERATED ALWAYS AS (subtotal - nilai_diskon + ongkos_kirim) STORED,
  status_pesanan  ENUM('MENUNGGU','DIPROSES','DIANTAR','SELESAI','DIBATALKAN') NOT NULL DEFAULT 'MENUNGGU',
  catatan_pesanan VARCHAR(255)  NULL,
  CONSTRAINT pk_pesanan PRIMARY KEY (id_pesanan),
  CONSTRAINT uq_pesanan_kode UNIQUE (kode_pesanan),
  CONSTRAINT fk_pesanan_pelanggan FOREIGN KEY (id_pelanggan)
    REFERENCES pelanggan (id_pelanggan)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_pesanan_alamat FOREIGN KEY (id_pelanggan, no_urut_alamat)
    REFERENCES alamat_pelanggan (id_pelanggan, no_urut_alamat)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_pesanan_merchant FOREIGN KEY (id_merchant)
    REFERENCES merchant (id_merchant)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_pesanan_driver FOREIGN KEY (id_driver)
    REFERENCES driver (id_driver)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT fk_pesanan_promo FOREIGN KEY (id_promo)
    REFERENCES promo (id_promo)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT chk_pesanan_jarak CHECK (jarak_km > 0),
  CONSTRAINT chk_pesanan_subtotal CHECK (subtotal >= 0),
  CONSTRAINT chk_pesanan_diskon CHECK (nilai_diskon >= 0 AND nilai_diskon <= subtotal),
  CONSTRAINT chk_pesanan_ongkir CHECK (ongkos_kirim >= 0),
  CONSTRAINT chk_pesanan_waktu_selesai CHECK (waktu_selesai IS NULL OR waktu_selesai >= waktu_pesan)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Transaksi utama pemesanan makanan daring';

-- 10. Tabel detail_pesanan (entitas asosiatif M:N; atribut turunan subtotal_item)
CREATE TABLE detail_pesanan (
  id_pesanan    INT           NOT NULL,
  id_menu       INT           NOT NULL,
  jumlah        INT           NOT NULL,
  harga_satuan  DECIMAL(12,2) NOT NULL,
  subtotal_item DECIMAL(12,2) GENERATED ALWAYS AS (jumlah * harga_satuan) STORED,
  catatan_item  VARCHAR(150)  NULL,
  CONSTRAINT pk_detail_pesanan PRIMARY KEY (id_pesanan, id_menu),
  CONSTRAINT fk_detail_pesanan FOREIGN KEY (id_pesanan)
    REFERENCES pesanan (id_pesanan)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_detail_menu FOREIGN KEY (id_menu)
    REFERENCES menu (id_menu)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_detail_jumlah CHECK (jumlah > 0),
  CONSTRAINT chk_detail_harga CHECK (harga_satuan >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Entitas asosiatif M:N antara pesanan dan menu';

-- 11. Tabel pembayaran (relasi 1:1 dengan pesanan via UNIQUE id_pesanan)
CREATE TABLE pembayaran (
  id_pembayaran INT           NOT NULL AUTO_INCREMENT,
  id_pesanan    INT           NOT NULL,
  metode_bayar  ENUM('TUNAI','QRIS','EWALLET','TRANSFER_BANK','DEBIT') NOT NULL,
  jumlah_bayar  DECIMAL(12,2) NOT NULL,
  waktu_bayar   DATETIME      NULL,
  referensi_trx VARCHAR(60)   NULL,
  status_bayar  ENUM('BELUM_BAYAR','LUNAS','GAGAL','REFUND') NOT NULL DEFAULT 'BELUM_BAYAR',
  CONSTRAINT pk_pembayaran PRIMARY KEY (id_pembayaran),
  CONSTRAINT uq_pembayaran_pesanan UNIQUE (id_pesanan),
  CONSTRAINT uq_pembayaran_ref UNIQUE (referensi_trx),
  CONSTRAINT fk_pembayaran_pesanan FOREIGN KEY (id_pesanan)
    REFERENCES pesanan (id_pesanan)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT chk_pembayaran_jumlah CHECK (jumlah_bayar >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Transaksi pembayaran relasi 1:1 dengan pesanan';

-- 12. Tabel log_status_pesanan (audit log otomatis oleh trigger)
CREATE TABLE log_status_pesanan (
  id_log      BIGINT       NOT NULL AUTO_INCREMENT,
  id_pesanan  INT          NOT NULL,
  status_lama VARCHAR(20)  NULL,
  status_baru VARCHAR(20)  NOT NULL,
  diubah_oleh VARCHAR(100) NOT NULL DEFAULT 'SYSTEM',
  waktu_ubah  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  keterangan  VARCHAR(255) NULL,
  CONSTRAINT pk_log_status PRIMARY KEY (id_log),
  CONSTRAINT fk_log_pesanan FOREIGN KEY (id_pesanan)
    REFERENCES pesanan (id_pesanan)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Audit log perubahan status pesanan yang diisi oleh trigger';
