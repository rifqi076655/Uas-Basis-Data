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


-- ============================================================================
-- 02_data.sql — Data Uji Fiktif Bersih Database db_antarrasa (AntarRasa)
-- Jumlah baris awal (sebelum transaksi uji di 06_transactions.sql):
--   pelanggan=16, alamat_pelanggan=20, merchant=15, merchant_telepon=22,
--   kategori_menu=15, menu=30, driver=15, promo=15,
--   pesanan=32, detail_pesanan=54, pembayaran=32, log_status_pesanan=16
-- Catatan:
--   - Seluruh data fiktif bertema lokal Purwodadi/Grobogan.
--   - Baris detail_pesanan (15, 18, 1, 2000.00, 'Cup kecil tambahan') memakai
--     harga historis khusus porsi tambahan kecil sehingga total sesuai subtotal.
-- ============================================================================

USE db_antarrasa;

-- 1. pelanggan (16 baris)
INSERT INTO `pelanggan` (`id_pelanggan`, `nama_lengkap`, `email`, `no_hp`, `password_hash`, `tgl_daftar`, `status_akun`) VALUES
(1, 'Adi Pratama', 'adi.pratama@example.com', '081200000001', '$2y$10$fiktifhash01', '2026-07-02', 'AKTIF'),
(2, 'Siti Rahmawati', 'siti.rahma@example.com', '081200000002', '$2y$10$fiktifhash02', '2026-07-05', 'AKTIF'),
(3, 'Budi Santoso', 'budi.santoso@example.com', '081200000003', '$2y$10$fiktifhash03', '2026-07-10', 'AKTIF'),
(4, 'Dewi Lestari', 'dewi.lestari@example.com', '081200000004', '$2y$10$fiktifhash04', '2026-07-14', 'AKTIF'),
(5, 'Fajar Nugroho', 'fajar.nugroho@example.com', '081200000005', '$2y$10$fiktifhash05', '2026-07-21', 'AKTIF'),
(6, 'Rina Kartika', 'rina.kartika@example.com', '081200000006', '$2y$10$fiktifhash06', '2026-08-01', 'AKTIF'),
(7, 'Hendra Wijaya', 'hendra.wijaya@example.com', '081200000007', '$2y$10$fiktifhash07', '2026-08-06', 'AKTIF'),
(8, 'Nadia Putri', 'nadia.putri@example.com', '081200000008', '$2y$10$fiktifhash08', '2026-08-12', 'AKTIF'),
(9, 'Bagus Setiawan', 'bagus.setiawan@example.com', '081200000009', '$2y$10$fiktifhash09', '2026-08-19', 'AKTIF'),
(10, 'Larasati Handayani', 'larasati.h@example.com', '081200000010', '$2y$10$fiktifhash10', '2026-09-03', 'AKTIF'),
(11, 'Rizki Kurniawan', 'rizki.k@example.com', '081200000011', '$2y$10$fiktifhash11', '2026-09-08', 'AKTIF'),
(12, 'Maya Puspita', 'maya.puspita@example.com', '081200000012', '$2y$10$fiktifhash12', '2026-09-15', 'AKTIF'),
(13, 'Galih Permana', 'galih.permana@example.com', '081200000013', '$2y$10$fiktifhash13', '2026-09-25', 'AKTIF'),
(14, 'Intan Wulandari', 'intan.wulan@example.com', '081200000014', '$2y$10$fiktifhash14', '2026-10-04', 'AKTIF'),
(15, 'Dimas Saputra', 'dimas.saputra@example.com', '081200000015', '$2y$10$fiktifhash15', '2026-10-12', 'AKTIF'),
(16, 'Tari Anggraini', 'tari.anggraini@example.com', '081200000016', '$2y$10$fiktifhash16', '2026-10-20', 'NONAKTIF');

-- 2. alamat_pelanggan (20 baris)
INSERT INTO `alamat_pelanggan` (`id_pelanggan`, `no_urut_alamat`, `label_alamat`, `alamat_lengkap`, `kelurahan`, `kecamatan`, `kode_pos`, `catatan_patokan`, `is_utama`) VALUES
(1, 1, 'Rumah', 'Jl. Diponegoro No. 12', 'Purwodadi', 'Purwodadi', '58111', 'Pagar hitam depan apotek', 1),
(1, 2, 'Kampus', 'Jl. Gajah Mada No. 7', 'Kuripan', 'Purwodadi', '58112', 'Gedung timur ruang lobi', 0),
(2, 1, 'Rumah', 'Jl. R. Suprapto No. 45', 'Purwodadi', 'Purwodadi', '58111', 'Sebelah toko buku', 1),
(2, 2, 'Kantor', 'Jl. A. Yani No. 28', 'Danyang', 'Purwodadi', '58113', 'Resepsionis lantai 1', 0),
(3, 1, 'Rumah', 'Jl. Dr. Sutomo No. 9', 'Kalongan', 'Purwodadi', '58114', 'Cat krem dekat mushola', 1),
(4, 1, 'Kost', 'Jl. Pemuda Gg. Melati No. 3', 'Purwodadi', 'Purwodadi', '58111', 'Pintu hijau sebelah kiri', 1),
(4, 2, 'Rumah', 'Jl. Raya Solo-Purwodadi Km 4', 'Getasrejo', 'Grobogan', '58152', 'Depan bengkel motor', 0),
(5, 1, 'Rumah', 'Jl. Kartini No. 19', 'Purwodadi', 'Purwodadi', '58111', 'Dekat perempatan selatan', 1),
(6, 1, 'Rumah', 'Jl. Hayam Wuruk No. 22', 'Kalongan', 'Purwodadi', '58114', 'Samping taman kecil', 1),
(7, 1, 'Kantor', 'Jl. S. Parman No. 15', 'Kuripan', 'Purwodadi', '58112', 'Parkiran sisi barat', 1),
(8, 1, 'Rumah', 'Jl. Bhayangkara No. 8', 'Purwodadi', 'Purwodadi', '58111', 'Dekat lapangan tenis', 1),
(9, 1, 'Rumah', 'Jl. Pahlawan No. 31', 'Danyang', 'Purwodadi', '58113', 'Gerbang besi abu-abu', 1),
(9, 2, 'Toko', 'Jl. Jend. Sudirman No. 50', 'Purwodadi', 'Purwodadi', '58111', 'Ruko nomor 3', 0),
(10, 1, 'Rumah', 'Jl. MT Haryono No. 14', 'Kalongan', 'Purwodadi', '58114', 'Sebelah laundry', 1),
(11, 1, 'Rumah', 'Jl. Veteran No. 6', 'Purwodadi', 'Purwodadi', '58111', 'Depan masjid besar', 1),
(12, 1, 'Rumah', 'Jl. Ahmad Dahlan No. 17', 'Kuripan', 'Purwodadi', '58112', 'Teras dengan pot bunga', 1),
(13, 1, 'Rumah', 'Jl. Raya Toroh No. 25', 'Depok', 'Toroh', '58171', 'Seberang minimarket', 1),
(14, 1, 'Rumah', 'Jl. Gatot Subroto No. 40', 'Danyang', 'Purwodadi', '58113', 'Belakang balai desa', 1),
(15, 1, 'Rumah', 'Jl. Raya Godong No. 11', 'Kemloko', 'Godong', '58162', 'Rumah pojok kanan', 1),
(16, 1, 'Rumah', 'Jl. Kenanga No. 5', 'Purwodadi', 'Purwodadi', '58111', 'Dekat sekolah dasar', 1);

-- 3. merchant (15 baris)
INSERT INTO `merchant` (`id_merchant`, `nama_merchant`, `alamat_jalan`, `kecamatan`, `kode_pos`, `jam_buka`, `jam_tutup`, `rating_rata`, `status_buka`, `tgl_gabung`) VALUES
(1, 'Warung Soto Bu Sri', 'Jl. R. Suprapto No. 10', 'Purwodadi', '58111', '06:30:00', '16:00:00', 4.80, 'BUKA', '2026-06-01'),
(2, 'Ayam Geprek Nusantara', 'Jl. Diponegoro No. 27', 'Purwodadi', '58111', '10:00:00', '22:00:00', 4.70, 'BUKA', '2026-06-03'),
(3, 'Bakmi Jawa Pak Slamet', 'Jl. Gajah Mada No. 18', 'Purwodadi', '58112', '16:00:00', '23:00:00', 4.85, 'BUKA', '2026-06-05'),
(4, 'Kopi Senja Purwodadi', 'Jl. Pemuda No. 9', 'Purwodadi', '58111', '09:00:00', '23:00:00', 4.75, 'BUKA', '2026-06-08'),
(5, 'Nasi Padang Minang Jaya', 'Jl. A. Yani No. 14', 'Purwodadi', '58113', '09:00:00', '21:30:00', 4.65, 'BUKA', '2026-06-12'),
(6, 'Martabak Manis Ceria', 'Jl. Kartini No. 33', 'Purwodadi', '58111', '16:00:00', '23:30:00', 4.60, 'BUKA', '2026-06-15'),
(7, 'Sate Kambing Mbah Jo', 'Jl. Raya Toroh No. 8', 'Toroh', '58171', '11:00:00', '21:00:00', 4.90, 'BUKA', '2026-06-18'),
(8, 'Seblak Pedas Nampol', 'Jl. Dr. Sutomo No. 21', 'Purwodadi', '58114', '11:00:00', '21:00:00', 4.50, 'BUKA', '2026-06-20'),
(9, 'Es Teh & Boba Segar', 'Jl. Jend. Sudirman No. 12', 'Purwodadi', '58111', '09:30:00', '22:00:00', 4.55, 'BUKA', '2026-06-25'),
(10, 'Bakso Urat Mas Agung', 'Jl. S. Parman No. 4', 'Purwodadi', '58112', '10:00:00', '21:00:00', 4.72, 'BUKA', '2026-07-01'),
(11, 'Dapur Sehat Organik', 'Jl. Bhayangkara No. 20', 'Purwodadi', '58111', '07:30:00', '19:30:00', 4.68, 'BUKA', '2026-07-04'),
(12, 'Dimsum & Ramen Kito', 'Jl. MT Haryono No. 29', 'Purwodadi', '58114', '12:00:00', '22:30:00', 4.62, 'BUKA', '2026-07-08'),
(13, 'Pecel Lele Lamongan 88', 'Jl. Gatot Subroto No. 16', 'Purwodadi', '58113', '17:00:00', '23:59:00', 4.58, 'BUKA', '2026-07-12'),
(14, 'Roti Bakar & Pisang Crispy', 'Jl. Veteran No. 19', 'Purwodadi', '58111', '14:00:00', '22:30:00', 4.45, 'TUTUP', '2026-07-15'),
(15, 'Swike Kuah Asli Grobogan', 'Jl. Raya Godong No. 3', 'Godong', '58162', '09:00:00', '20:30:00', 4.82, 'BUKA', '2026-07-18');

-- 4. merchant_telepon (22 baris)
INSERT INTO `merchant_telepon` (`id_merchant`, `no_telepon`, `jenis_kontak`) VALUES
(1, '0292421001', 'KASIR'),
(1, '085200001001', 'WHATSAPP'),
(2, '085200001002', 'KASIR'),
(2, '085200002002', 'WHATSAPP'),
(3, '085200001003', 'KASIR'),
(4, '0292421004', 'ADMIN'),
(4, '085200001004', 'WHATSAPP'),
(5, '085200001005', 'KASIR'),
(5, '085200002005', 'CABANG'),
(6, '085200001006', 'WHATSAPP'),
(7, '085200001007', 'KASIR'),
(7, '085200002007', 'ADMIN'),
(8, '085200001008', 'WHATSAPP'),
(9, '085200001009', 'KASIR'),
(10, '085200001010', 'KASIR'),
(10, '085200002010', 'WHATSAPP'),
(11, '085200001011', 'ADMIN'),
(12, '085200001012', 'WHATSAPP'),
(13, '085200001013', 'KASIR'),
(14, '085200001014', 'WHATSAPP'),
(15, '0292421015', 'KASIR'),
(15, '085200001015', 'WHATSAPP');

-- 5. kategori_menu (15 baris)
INSERT INTO `kategori_menu` (`id_kategori`, `nama_kategori`, `deskripsi`) VALUES
(1, 'Makanan Berat', 'Hidangan utama berbasis nasi, mi, atau lauk mengenyangkan'),
(2, 'Ayam & Daging', 'Olahan ayam, sapi, dan kambing goreng/bakar/panggang'),
(3, 'Mie & Bakso', 'Aneka bakmi, ramen, bakso kuah, dan mi pedas'),
(4, 'Minuman Kopi', 'Espresso, latte, kopi susu gula aren, dan manual brew'),
(5, 'Minuman Segar', 'Es teh, jus buah, susu boba, dan minuman dingin non-kopi'),
(6, 'Camilan & Snack', 'Martabak, dimsum, pisang goreng, dan makanan ringan'),
(7, 'Makanan Sehat', 'Salad, rice bowl rendah kalori, dan menu organik'),
(8, 'Makanan Pedas', 'Seblak, geprek level pedas, dan sambal khas Nusantara'),
(9, 'Kuliner Tradisional', 'Masakan daerah khas Grobogan dan Jawa Tengah'),
(10, 'Roti & Dessert', 'Roti bakar, kue manis, dan hidangan penutup'),
(11, 'Seafood & Ikan', 'Aneka olahan ikan air tawar, udang, cumi, dan seafood bakar/goreng'),
(12, 'Sate & Bakaran', 'Berbagai sate ayam, kambing, sapi, dan lauk bakar bumbu kecap'),
(13, 'Sarapan & Bubur', 'Bubur ayam, nasi kuning, lontong sayur, dan menu pagi'),
(14, 'Olahan Tahu & Tempe', 'Lauk nabati goreng, bacem, penyet, dan tempe mendoan'),
(15, 'Frozen & Siap Masak', 'Paket makanan beku dan bumbu siap masak dari mitra UMKM');

-- 6. menu (30 baris)
INSERT INTO `menu` (`id_menu`, `id_merchant`, `id_kategori`, `nama_menu`, `deskripsi`, `harga`, `stok`, `status_menu`) VALUES
(1, 1, 9, 'Soto Ayam Kampung', 'Soto bening kuah gurih dengan suwiran ayam kampung', 16000.00, 45, 'TERSEDIA'),
(2, 1, 9, 'Soto Daging Sapi', 'Soto kuah rempah dengan irisan daging sapi empuk', 22000.00, 30, 'TERSEDIA'),
(3, 2, 8, 'Paket Geprek Original', 'Ayam geprek renyah sambal bawang + nasi hangat', 18000.00, 50, 'TERSEDIA'),
(4, 2, 8, 'Paket Geprek Keju Mozza', 'Ayam geprek topping keju mozzarella leleh + nasi', 24000.00, 35, 'TERSEDIA'),
(5, 3, 3, 'Bakmi Jawa Goreng', 'Bakmi goreng bumbu kemiri masak arang', 20000.00, 40, 'TERSEDIA'),
(6, 3, 3, 'Bakmi Jawa Godog', 'Bakmi kuah hangat kaldu ayam kampung', 20000.00, 38, 'TERSEDIA'),
(7, 4, 4, 'Es Kopi Susu Senja', 'Espresso house blend dengan susu segar dan gula aren', 18000.00, 60, 'TERSEDIA'),
(8, 4, 4, 'Caffe Latte Panas', 'Double shot espresso dan steamed milk lembut', 22000.00, 50, 'TERSEDIA'),
(9, 4, 6, 'Croissant Mentega', 'Croissant butter panggang renyah', 19000.00, 20, 'TERSEDIA'),
(10, 5, 1, 'Nasi Rendang Sapi', 'Nasi putih, rendang daging sapi, daun singkong, sambal', 28000.00, 25, 'TERSEDIA'),
(11, 5, 1, 'Nasi Ayam Pop', 'Nasi putih, ayam pop khas Minang, sambal balado', 24000.00, 30, 'TERSEDIA'),
(12, 6, 6, 'Martabak Coklat Keju', 'Martabak manis tebal topping coklat dan keju cheddar', 32000.00, 20, 'TERSEDIA'),
(13, 6, 10, 'Martabak Pandan Jagung', 'Martabak manis rasa pandan dengan jagung manis', 28000.00, 18, 'TERSEDIA'),
(14, 7, 2, 'Sate Kambing Muda 10 Tusuk', 'Sate kambing bakar bumbu kecap merica', 42000.00, 25, 'TERSEDIA'),
(15, 7, 9, 'Gule Kambing Kuah Santan', 'Gule kambing empuk bumbu rempah Jawa', 35000.00, 20, 'TERSEDIA'),
(16, 8, 8, 'Seblak Komplit Level 3', 'Kerupuk, ceker, sosis, makaroni kuah kencur pedas', 17000.00, 40, 'TERSEDIA'),
(17, 8, 8, 'Seblak Seafood Spesial', 'Seblak kuah pedas dengan udang, cumi, dan fishball', 25000.00, 22, 'TERSEDIA'),
(18, 9, 5, 'Es Teh Lemon Jumbo', 'Es teh segar perasan lemon asli ukuran jumbo', 10000.00, 80, 'TERSEDIA'),
(19, 9, 5, 'Brown Sugar Boba Milk', 'Susu segar dengan boba kenyal dan gula aren', 16000.00, 55, 'TERSEDIA'),
(20, 10, 3, 'Bakso Urat Komplit', 'Bakso urat besar, tahu, siomay, dan mi kuning', 19000.00, 40, 'TERSEDIA'),
(21, 10, 3, 'Bakso Beranak Spesial', 'Bakso jumbo isi bakso kecil dan telur puyuh', 28000.00, 15, 'TERSEDIA'),
(22, 11, 7, 'Salad Ayam Panggang', 'Selada, tomat ceri, dada ayam panggang, saus wijen', 27000.00, 20, 'TERSEDIA'),
(23, 11, 7, 'Rice Bowl Salmon Teriyaki', 'Nasi merah, salmon panggang teriyaki, brokoli', 45000.00, 12, 'TERSEDIA'),
(24, 12, 6, 'Dimsum Ayam Udang (5 pcs)', 'Dimsum kukus isi ayam dan udang dengan chili oil', 21000.00, 35, 'TERSEDIA'),
(25, 12, 3, 'Ramen Miso Kito', 'Mi ramen kuah miso gurih, chashu ayam, telur ajitama', 30000.00, 25, 'TERSEDIA'),
(26, 13, 2, 'Pecel Lele Kremes', 'Lele goreng kremes, nasi, lalapan, sambal terasi', 18000.00, 35, 'TERSEDIA'),
(27, 13, 2, 'Ayam Bakar Madu', 'Ayam bakar oles madu gurih manis + nasi hangat', 24000.00, 25, 'TERSEDIA'),
(28, 14, 10, 'Roti Bakar Coklat Pisang', 'Roti tawar bakar mentega isi pisang dan coklat lumer', 15000.00, 15, 'TERSEDIA'),
(29, 15, 9, 'Swike Kuah Tauco Spesial', 'Swike khas Grobogan kuah tauco gurih hangat', 32000.00, 20, 'TERSEDIA'),
(30, 15, 9, 'Swike Goreng Mentega', 'Swike goreng tepung saus mentega manis gurih', 34000.00, 15, 'TERSEDIA');

-- 7. driver (15 baris)
INSERT INTO `driver` (`id_driver`, `id_driver_mentor`, `nama_driver`, `no_hp`, `plat_nomor`, `jenis_kendaraan`, `status_driver`, `rating_rata`, `tgl_gabung`) VALUES
(1, NULL, 'Agus Supriyanto', '081300000001', 'K 2101 GR', 'MOTOR', 'TERSEDIA', 4.90, '2026-06-01'),
(2, NULL, 'Joko Widodo P.', '081300000002', 'K 2102 GR', 'MOTOR', 'TERSEDIA', 4.85, '2026-06-03'),
(3, NULL, 'Slamet Riyadi', '081300000003', 'K 2103 GR', 'MOTOR', 'MENGANTAR', 4.88, '2026-06-05'),
(4, 1, 'Eko Prasetyo', '081300000004', 'K 2104 GR', 'MOTOR', 'TERSEDIA', 4.75, '2026-06-20'),
(5, 1, 'Deni Kurniawan', '081300000005', 'K 2105 GR', 'MOTOR', 'TERSEDIA', 4.70, '2026-06-25'),
(6, 2, 'Wahyu Hidayat', '081300000006', 'K 2106 GR', 'SEPEDA_LISTRIK', 'TERSEDIA', 4.65, '2026-07-02'),
(7, 2, 'Rudi Hartono', '081300000007', 'K 2107 GR', 'MOTOR', 'MENGANTAR', 4.80, '2026-07-08'),
(8, 3, 'Arif Budiman', '081300000008', 'K 2108 GR', 'MOTOR', 'TERSEDIA', 4.60, '2026-07-12'),
(9, 3, 'Taufik Ismail', '081300000009', 'K 2109 GR', 'MOTOR', 'OFFLINE', 4.55, '2026-07-18'),
(10, 1, 'Yusuf Maulana', '081300000010', 'K 2110 GR', 'MOTOR', 'TERSEDIA', 4.78, '2026-07-24'),
(11, 2, 'Imam Syafi\'i', '081300000011', 'K 2111 GR', 'MOBIL', 'TERSEDIA', 4.92, '2026-08-01'),
(12, 3, 'Bambang Pamungkas', '081300000012', 'K 2112 GR', 'MOTOR', 'TERSEDIA', 4.68, '2026-08-05'),
(13, 1, 'Cahyo Utomo', '081300000013', 'K 2113 GR', 'SEPEDA_LISTRIK', 'TERSEDIA', 4.50, '2026-08-10'),
(14, 2, 'Ilham Akbar', '081300000014', 'K 2114 GR', 'MOTOR', 'OFFLINE', 4.40, '2026-08-16'),
(15, 3, 'Zainal Abidin', '081300000015', 'K 2115 GR', 'MOTOR', 'TERSEDIA', 4.72, '2026-08-22');

-- 8. promo (15 baris)
INSERT INTO `promo` (`id_promo`, `kode_promo`, `nama_promo`, `tipe_diskon`, `nilai_promo`, `min_belanja`, `maks_diskon`, `kuota`, `tgl_mulai`, `tgl_selesai`, `status_promo`) VALUES
(1, 'HEMAT10', 'Diskon 10% Semua Menu', 'PERSEN', 10.00, 30000.00, 15000.00, 100, '2026-09-01', '2026-12-31', 'AKTIF'),
(2, 'MAKAN5K', 'Potongan Langsung Rp5.000', 'NOMINAL', 5000.00, 25000.00, 5000.00, 150, '2026-09-01', '2026-12-31', 'AKTIF'),
(3, 'WEEKEND20', 'Diskon Akhir Pekan 20%', 'PERSEN', 20.00, 50000.00, 20000.00, 80, '2026-10-01', '2026-12-31', 'AKTIF'),
(4, 'GRATISONGKIR', 'Potongan Ongkir Rp8.000', 'NOMINAL', 8000.00, 35000.00, 8000.00, 200, '2026-09-15', '2026-12-31', 'AKTIF'),
(5, 'KAMPUS15', 'Spesial Mahasiswa 15%', 'PERSEN', 15.00, 20000.00, 12000.00, 120, '2026-10-01', '2026-12-31', 'AKTIF'),
(6, 'GEPREK7K', 'Diskon Pedas Rp7.000', 'NOMINAL', 7000.00, 35000.00, 7000.00, 60, '2026-10-10', '2026-12-31', 'AKTIF'),
(7, 'GAJIAN25', 'Promo Tanggal Tua-Muda 25%', 'PERSEN', 25.00, 75000.00, 25000.00, 40, '2026-11-25', '2026-12-31', 'AKTIF'),
(8, 'KOPI10K', 'Ngopi Sore Potongan Rp10K', 'NOMINAL', 10000.00, 40000.00, 10000.00, 50, '2026-11-01', '2026-12-31', 'AKTIF'),
(9, 'TAHUNBARU30', 'Promo Akhir Tahun 30%', 'PERSEN', 30.00, 100000.00, 30000.00, 30, '2026-12-20', '2027-01-05', 'AKTIF'),
(10, 'FLASHOLD', 'Promo Kilat (Berakhir)', 'NOMINAL', 6000.00, 20000.00, 6000.00, 0, '2026-08-01', '2026-08-31', 'NONAKTIF'),
(11, 'SARAPAN15', 'Promo Sarapan Pagi 15%', 'PERSEN', 15.00, 25000.00, 10000.00, 60, '2026-10-01', '2026-12-31', 'AKTIF'),
(12, 'ONGKIR5K', 'Potongan Ongkir Rp5.000', 'NOMINAL', 5000.00, 20000.00, 5000.00, 100, '2026-10-01', '2026-12-31', 'AKTIF'),
(13, 'KELUARGA20', 'Paket Hemat Keluarga 20%', 'PERSEN', 20.00, 100000.00, 25000.00, 40, '2026-11-01', '2026-12-31', 'AKTIF'),
(14, 'MALAM8K', 'Promo Makan Malam Rp8.000', 'NOMINAL', 8000.00, 45000.00, 8000.00, 75, '2026-11-01', '2026-12-31', 'AKTIF'),
(15, 'RAMADANOLD', 'Promo Musiman (Berakhir)', 'NOMINAL', 10000.00, 50000.00, 10000.00, 0, '2026-03-01', '2026-03-31', 'NONAKTIF');

-- 9. pesanan (32 baris)
INSERT INTO `pesanan` (`id_pesanan`, `kode_pesanan`, `id_pelanggan`, `no_urut_alamat`, `id_merchant`, `id_driver`, `id_promo`, `waktu_pesan`, `waktu_selesai`, `jarak_km`, `subtotal`, `nilai_diskon`, `ongkos_kirim`, `status_pesanan`, `catatan_pesanan`) VALUES
(1, 'AR-202609-001', 1, 1, 1, 1, NULL, '2026-09-05 08:10:00', '2026-09-05 08:38:00', 1.80, 38000.00, 0.00, 8000.00, 'SELESAI', 'Tidak pakai seledri'),
(2, 'AR-202609-002', 2, 1, 2, 2, 2, '2026-09-08 12:15:00', '2026-09-08 12:47:00', 2.40, 42000.00, 5000.00, 9000.00, 'SELESAI', 'Sambal dipisah'),
(3, 'AR-202609-003', 3, 1, 3, 3, 1, '2026-09-12 18:20:00', '2026-09-12 18:55:00', 3.10, 40000.00, 4000.00, 10750.00, 'SELESAI', 'Pedas sedang'),
(4, 'AR-202609-004', 4, 1, 4, 4, NULL, '2026-09-15 15:00:00', '2026-09-15 15:24:00', 1.50, 36000.00, 0.00, 8000.00, 'SELESAI', 'Less sugar'),
(5, 'AR-202609-005', 5, 1, 5, 5, 4, '2026-09-20 12:40:00', '2026-09-20 13:16:00', 2.80, 52000.00, 8000.00, 10000.00, 'SELESAI', 'Extra kuah gulai'),
(6, 'AR-202609-006', 6, 1, 6, 6, NULL, '2026-09-24 19:30:00', '2026-09-24 20:02:00', 2.00, 60000.00, 0.00, 8000.00, 'SELESAI', 'Potong kotak kecil'),
(7, 'AR-202609-007', 7, 1, 7, 7, 3, '2026-09-27 17:10:00', '2026-09-27 18:05:00', 5.20, 77000.00, 15400.00, 16000.00, 'SELESAI', 'Jangan terlalu gosong'),
(8, 'AR-202610-008', 8, 1, 8, 8, NULL, '2026-10-02 13:05:00', '2026-10-02 13:34:00', 1.90, 42000.00, 0.00, 8000.00, 'SELESAI', 'Tanpa ceker'),
(9, 'AR-202610-009', 9, 1, 9, 10, 5, '2026-10-05 14:20:00', '2026-10-05 14:42:00', 1.40, 26000.00, 3900.00, 8000.00, 'SELESAI', 'Es normal'),
(10, 'AR-202610-010', 10, 1, 10, 11, NULL, '2026-10-09 11:45:00', '2026-10-09 12:15:00', 2.20, 47000.00, 0.00, 8500.00, 'SELESAI', 'Sambal 2 sendok'),
(11, 'AR-202610-011', 1, 2, 2, 1, 6, '2026-10-12 12:00:00', '2026-10-12 12:28:00', 1.70, 42000.00, 7000.00, 8000.00, 'SELESAI', 'Titip pos satpam'),
(12, 'AR-202610-012', 2, 2, 11, 2, 1, '2026-10-16 11:30:00', '2026-10-16 12:08:00', 3.40, 72000.00, 7200.00, 11500.00, 'SELESAI', 'Dressing dipisah'),
(13, 'AR-202610-013', 11, 1, 12, 4, NULL, '2026-10-20 18:40:00', '2026-10-20 19:12:00', 2.60, 51000.00, 0.00, 9500.00, 'SELESAI', 'Minta sumpit 2'),
(14, 'AR-202610-014', 12, 1, 13, 5, NULL, '2026-10-24 19:15:00', '2026-10-24 19:50:00', 3.00, 42000.00, 0.00, 10500.00, 'SELESAI', 'Sambal tidak terlalu pedas'),
(15, 'AR-202610-015', 13, 1, 15, 11, 3, '2026-10-28 12:20:00', '2026-10-28 13:18:00', 6.40, 66000.00, 13200.00, 19000.00, 'SELESAI', 'Kuah banyak'),
(16, 'AR-202610-016', 14, 1, 8, NULL, NULL, '2026-10-30 16:00:00', NULL, 2.50, 17000.00, 0.00, 9250.00, 'DIBATALKAN', 'Pelanggan salah pilih alamat'),
(17, 'AR-202611-017', 1, 1, 5, 1, 1, '2026-11-02 12:10:00', '2026-11-02 12:37:00', 1.90, 56000.00, 5600.00, 8000.00, 'SELESAI', 'Nasi dipisah'),
(18, 'AR-202611-018', 3, 1, 1, 2, 2, '2026-11-05 08:45:00', '2026-11-05 09:11:00', 2.00, 32000.00, 5000.00, 8000.00, 'SELESAI', 'Extra jeruk nipis'),
(19, 'AR-202611-019', 4, 2, 7, 12, NULL, '2026-11-08 17:30:00', '2026-11-08 18:10:00', 4.50, 84000.00, 0.00, 14250.00, 'SELESAI', 'Kecap manis sedikit'),
(20, 'AR-202611-020', 5, 1, 4, 10, 8, '2026-11-11 16:15:00', '2026-11-11 16:40:00', 1.60, 59000.00, 10000.00, 8000.00, 'SELESAI', 'Susu oat bila ada'),
(21, 'AR-202611-021', 6, 1, 12, 13, 4, '2026-11-14 18:50:00', '2026-11-14 19:27:00', 2.70, 60000.00, 8000.00, 9750.00, 'SELESAI', 'Kuah hangat'),
(22, 'AR-202611-022', 7, 1, 10, 15, NULL, '2026-11-17 12:30:00', '2026-11-17 12:58:00', 1.80, 47000.00, 0.00, 8000.00, 'SELESAI', 'Tanpa bawang goreng'),
(23, 'AR-202611-023', 8, 1, 2, 6, NULL, '2026-11-20 19:00:00', '2026-11-20 19:29:00', 2.10, 48000.00, 0.00, 8250.00, 'SELESAI', 'Level 2 saja'),
(24, 'AR-202611-024', 9, 2, 3, 8, 1, '2026-11-23 19:40:00', '2026-11-23 20:14:00', 2.30, 40000.00, 4000.00, 8750.00, 'SELESAI', 'Tidak pakai kol'),
(25, 'AR-202611-025', 10, 1, 5, 4, 7, '2026-11-26 12:25:00', '2026-11-26 13:00:00', 3.20, 80000.00, 20000.00, 11000.00, 'SELESAI', 'Bungkus rapi'),
(26, 'AR-202611-026', 15, 1, 15, NULL, NULL, '2026-11-28 13:10:00', NULL, 3.50, 32000.00, 0.00, 11750.00, 'DIBATALKAN', 'Stok kuah habis mendadak'),
(27, 'AR-202612-027', 1, 1, 4, 5, 8, '2026-12-03 15:30:00', '2026-12-03 15:56:00', 1.70, 40000.00, 10000.00, 8000.00, 'SELESAI', 'Dingin es banyak'),
(28, 'AR-202612-028', 2, 1, 7, 1, 3, '2026-12-07 18:00:00', '2026-12-07 18:42:00', 4.80, 77000.00, 15400.00, 15000.00, 'SELESAI', 'Acar dipisah'),
(29, 'AR-202612-029', 11, 1, 1, 10, NULL, '2026-12-11 09:05:00', '2026-12-11 09:30:00', 1.50, 38000.00, 0.00, 8000.00, 'SELESAI', 'Minta sambal banyak'),
(30, 'AR-202612-030', 12, 1, 13, 12, 2, '2026-12-15 19:20:00', '2026-12-15 19:55:00', 2.90, 42000.00, 5000.00, 10250.00, 'SELESAI', 'Lalapan komplit'),
(31, 'AR-202612-031', 5, 1, 3, 3, NULL, '2026-12-22 10:50:00', NULL, 2.50, 40000.00, 0.00, 9250.00, 'DIANTAR', 'Sedang dalam perjalanan'),
(32, 'AR-202612-032', 4, 1, 11, 7, NULL, '2026-12-22 11:05:00', NULL, 1.80, 45000.00, 0.00, 8000.00, 'DIPROSES', 'Harap tanpa wijen');

-- 10. detail_pesanan (54 baris)
INSERT INTO `detail_pesanan` (`id_pesanan`, `id_menu`, `jumlah`, `harga_satuan`, `catatan_item`) VALUES
(1, 1, 1, 16000.00, NULL),
(1, 2, 1, 22000.00, 'Kuah banyak'),
(2, 3, 1, 18000.00, 'Level 2'),
(2, 4, 1, 24000.00, 'Keju extra'),
(3, 5, 1, 20000.00, NULL),
(3, 6, 1, 20000.00, NULL),
(4, 7, 2, 18000.00, 'Less sugar'),
(5, 10, 1, 28000.00, NULL),
(5, 11, 1, 24000.00, NULL),
(6, 12, 1, 32000.00, NULL),
(6, 13, 1, 28000.00, NULL),
(7, 14, 1, 42000.00, NULL),
(7, 15, 1, 35000.00, NULL),
(8, 16, 1, 17000.00, NULL),
(8, 17, 1, 25000.00, NULL),
(9, 18, 1, 10000.00, NULL),
(9, 19, 1, 16000.00, NULL),
(10, 20, 1, 19000.00, NULL),
(10, 21, 1, 28000.00, NULL),
(11, 3, 1, 18000.00, NULL),
(11, 4, 1, 24000.00, NULL),
(12, 22, 1, 27000.00, NULL),
(12, 23, 1, 45000.00, NULL),
(13, 24, 1, 21000.00, NULL),
(13, 25, 1, 30000.00, NULL),
(14, 26, 1, 18000.00, NULL),
(14, 27, 1, 24000.00, NULL),
(15, 18, 1, 2000.00, 'Cup kecil tambahan'),
(15, 29, 2, 32000.00, 'Porsi pisah'),
(16, 16, 1, 17000.00, NULL),
(17, 10, 2, 28000.00, NULL),
(18, 1, 2, 16000.00, NULL),
(19, 14, 2, 42000.00, NULL),
(20, 7, 2, 18000.00, NULL),
(20, 8, 1, 23000.00, 'Upsize besar'),
(21, 25, 2, 30000.00, NULL),
(22, 20, 1, 19000.00, NULL),
(22, 21, 1, 28000.00, NULL),
(23, 4, 2, 24000.00, NULL),
(24, 5, 2, 20000.00, NULL),
(25, 10, 2, 28000.00, NULL),
(25, 11, 1, 24000.00, NULL),
(26, 29, 1, 32000.00, NULL),
(27, 7, 1, 18000.00, NULL),
(27, 8, 1, 22000.00, NULL),
(28, 14, 1, 42000.00, NULL),
(28, 15, 1, 35000.00, NULL),
(29, 1, 1, 16000.00, NULL),
(29, 2, 1, 22000.00, NULL),
(30, 26, 1, 18000.00, NULL),
(30, 27, 1, 24000.00, NULL),
(31, 5, 1, 20000.00, NULL),
(31, 6, 1, 20000.00, NULL),
(32, 23, 1, 45000.00, NULL);

-- 11. pembayaran (32 baris)
INSERT INTO `pembayaran` (`id_pembayaran`, `id_pesanan`, `metode_bayar`, `jumlah_bayar`, `waktu_bayar`, `referensi_trx`, `status_bayar`) VALUES
(1, 1, 'QRIS', 46000.00, '2026-09-05 08:11:00', 'TRX-AR-0001', 'LUNAS'),
(2, 2, 'EWALLET', 46000.00, '2026-09-08 12:16:00', 'TRX-AR-0002', 'LUNAS'),
(3, 3, 'TUNAI', 46750.00, '2026-09-12 18:55:00', 'TRX-AR-0003', 'LUNAS'),
(4, 4, 'QRIS', 44000.00, '2026-09-15 15:01:00', 'TRX-AR-0004', 'LUNAS'),
(5, 5, 'TRANSFER_BANK', 54000.00, '2026-09-20 12:42:00', 'TRX-AR-0005', 'LUNAS'),
(6, 6, 'EWALLET', 68000.00, '2026-09-24 19:31:00', 'TRX-AR-0006', 'LUNAS'),
(7, 7, 'QRIS', 77600.00, '2026-09-27 17:12:00', 'TRX-AR-0007', 'LUNAS'),
(8, 8, 'TUNAI', 50000.00, '2026-10-02 13:34:00', 'TRX-AR-0008', 'LUNAS'),
(9, 9, 'EWALLET', 30100.00, '2026-10-05 14:21:00', 'TRX-AR-0009', 'LUNAS'),
(10, 10, 'QRIS', 55500.00, '2026-10-09 11:46:00', 'TRX-AR-0010', 'LUNAS'),
(11, 11, 'EWALLET', 43000.00, '2026-10-12 12:01:00', 'TRX-AR-0011', 'LUNAS'),
(12, 12, 'DEBIT', 76300.00, '2026-10-16 11:32:00', 'TRX-AR-0012', 'LUNAS'),
(13, 13, 'QRIS', 60500.00, '2026-10-20 18:41:00', 'TRX-AR-0013', 'LUNAS'),
(14, 14, 'TUNAI', 52500.00, '2026-10-24 19:50:00', 'TRX-AR-0014', 'LUNAS'),
(15, 15, 'TRANSFER_BANK', 71800.00, '2026-10-28 12:22:00', 'TRX-AR-0015', 'LUNAS'),
(16, 16, 'EWALLET', 26250.00, '2026-10-30 16:05:00', 'TRX-AR-0016', 'REFUND'),
(17, 17, 'QRIS', 58400.00, '2026-11-02 12:11:00', 'TRX-AR-0017', 'LUNAS'),
(18, 18, 'TUNAI', 35000.00, '2026-11-05 09:11:00', 'TRX-AR-0018', 'LUNAS'),
(19, 19, 'TRANSFER_BANK', 98250.00, '2026-11-08 17:32:00', 'TRX-AR-0019', 'LUNAS'),
(20, 20, 'EWALLET', 57000.00, '2026-11-11 16:16:00', 'TRX-AR-0020', 'LUNAS'),
(21, 21, 'QRIS', 61750.00, '2026-11-14 18:51:00', 'TRX-AR-0021', 'LUNAS'),
(22, 22, 'TUNAI', 55000.00, '2026-11-17 12:58:00', 'TRX-AR-0022', 'LUNAS'),
(23, 23, 'QRIS', 56250.00, '2026-11-20 19:01:00', 'TRX-AR-0023', 'LUNAS'),
(24, 24, 'EWALLET', 44750.00, '2026-11-23 19:41:00', 'TRX-AR-0024', 'LUNAS'),
(25, 25, 'DEBIT', 71000.00, '2026-11-26 12:26:00', 'TRX-AR-0025', 'LUNAS'),
(26, 26, 'QRIS', 43750.00, '2026-11-28 13:15:00', 'TRX-AR-0026', 'REFUND'),
(27, 27, 'EWALLET', 38000.00, '2026-12-03 15:31:00', 'TRX-AR-0027', 'LUNAS'),
(28, 28, 'QRIS', 76600.00, '2026-12-07 18:02:00', 'TRX-AR-0028', 'LUNAS'),
(29, 29, 'TUNAI', 46000.00, '2026-12-11 09:30:00', 'TRX-AR-0029', 'LUNAS'),
(30, 30, 'QRIS', 47250.00, '2026-12-15 19:21:00', 'TRX-AR-0030', 'LUNAS'),
(31, 31, 'EWALLET', 49250.00, '2026-12-22 10:51:00', 'TRX-AR-0031', 'LUNAS'),
(32, 32, 'QRIS', 53000.00, NULL, 'TRX-AR-0032', 'BELUM_BAYAR');

-- 12. log_status_pesanan (16 baris)
INSERT INTO `log_status_pesanan` (`id_log`, `id_pesanan`, `status_lama`, `status_baru`, `diubah_oleh`, `waktu_ubah`, `keterangan`) VALUES
(1, 1, NULL, 'MENUNGGU', 'SYSTEM', '2026-09-05 08:10:00', 'Pesanan dibuat'),
(2, 1, 'MENUNGGU', 'DIPROSES', 'MERCHANT', '2026-09-05 08:12:00', 'Pembayaran terkonfirmasi'),
(3, 1, 'DIPROSES', 'DIANTAR', 'DRIVER', '2026-09-05 08:22:00', 'Pesanan diambil kurir'),
(4, 1, 'DIANTAR', 'SELESAI', 'DRIVER', '2026-09-05 08:38:00', 'Diterima pelanggan'),
(5, 16, NULL, 'MENUNGGU', 'SYSTEM', '2026-10-30 16:00:00', 'Pesanan dibuat'),
(6, 16, 'MENUNGGU', 'DIBATALKAN', 'PELANGGAN', '2026-10-30 16:04:00', 'Salah pilih alamat'),
(7, 26, NULL, 'MENUNGGU', 'SYSTEM', '2026-11-28 13:10:00', 'Pesanan dibuat'),
(8, 26, 'MENUNGGU', 'DIBATALKAN', 'MERCHANT', '2026-11-28 13:14:00', 'Stok habis mendadak'),
(9, 31, NULL, 'MENUNGGU', 'SYSTEM', '2026-12-22 10:50:00', 'Pesanan dibuat'),
(10, 31, 'MENUNGGU', 'DIPROSES', 'MERCHANT', '2026-12-22 10:52:00', 'Sedang dimasak'),
(11, 31, 'DIPROSES', 'DIANTAR', 'DRIVER', '2026-12-22 11:02:00', 'Menuju alamat pelanggan'),
(12, 32, NULL, 'MENUNGGU', 'SYSTEM', '2026-12-22 11:05:00', 'Pesanan dibuat'),
(13, 32, 'MENUNGGU', 'DIPROSES', 'MERCHANT', '2026-12-22 11:08:00', 'Menunggu konfirmasi bayar'),
(14, 27, 'DIANTAR', 'SELESAI', 'DRIVER', '2026-12-03 15:56:00', 'Selesai tepat waktu'),
(15, 28, 'DIANTAR', 'SELESAI', 'DRIVER', '2026-12-07 18:42:00', 'Selesai'),
(16, 30, 'DIANTAR', 'SELESAI', 'DRIVER', '2026-12-15 19:55:00', 'Selesai');


-- ============================================================================
-- 03_views_indexes.sql — View, Indeks Komposit, dan Pengujian EXPLAIN
-- Database: db_antarrasa (AntarRasa)
-- ============================================================================

USE db_antarrasa;

-- 1. View Ringkasan Pesanan Lintas Tabel (Operasional Kasir & Auditor)
CREATE OR REPLACE VIEW vw_ringkasan_pesanan AS
SELECT
  p.id_pesanan,
  p.kode_pesanan,
  pl.nama_lengkap AS nama_pelanggan,
  ap.label_alamat,
  CONCAT(ap.alamat_lengkap, ', ', ap.kecamatan) AS alamat_kirim,
  m.nama_merchant,
  COALESCE(d.nama_driver, 'Belum Ditugaskan') AS nama_driver,
  pr.kode_promo,
  p.waktu_pesan,
  p.waktu_selesai,
  TIMESTAMPDIFF(MINUTE, p.waktu_pesan, p.waktu_selesai) AS lama_antar_menit,
  p.subtotal,
  p.nilai_diskon,
  p.ongkos_kirim,
  p.total_bayar,
  p.status_pesanan,
  pb.metode_bayar,
  pb.status_bayar
FROM pesanan p
JOIN pelanggan pl ON pl.id_pelanggan = p.id_pelanggan
JOIN alamat_pelanggan ap
  ON ap.id_pelanggan = p.id_pelanggan
 AND ap.no_urut_alamat = p.no_urut_alamat
JOIN merchant m ON m.id_merchant = p.id_merchant
LEFT JOIN driver d ON d.id_driver = p.id_driver
LEFT JOIN promo pr ON pr.id_promo = p.id_promo
LEFT JOIN pembayaran pb ON pb.id_pesanan = p.id_pesanan;

-- 2. View Performa Merchant (Laporan Manajer)
CREATE OR REPLACE VIEW vw_performa_merchant AS
SELECT
  m.id_merchant,
  m.nama_merchant,
  m.kecamatan,
  m.rating_rata,
  COUNT(DISTINCT CASE WHEN p.status_pesanan = 'SELESAI' THEN p.id_pesanan END) AS pesanan_selesai,
  COUNT(DISTINCT CASE WHEN p.status_pesanan = 'DIBATALKAN' THEN p.id_pesanan END) AS pesanan_batal,
  COALESCE(SUM(CASE WHEN p.status_pesanan = 'SELESAI' THEN p.subtotal - p.nilai_diskon ELSE 0 END), 0) AS total_omzet_bersih
FROM merchant m
LEFT JOIN pesanan p ON p.id_merchant = m.id_merchant
GROUP BY m.id_merchant, m.nama_merchant, m.kecamatan, m.rating_rata;

-- 3. View Kinerja Driver (Monitoring Waktu Antar & Ongkir)
CREATE OR REPLACE VIEW vw_kinerja_driver AS
SELECT
  d.id_driver,
  d.nama_driver,
  d.jenis_kendaraan,
  dm.nama_driver AS nama_mentor,
  d.status_driver,
  COUNT(CASE WHEN p.status_pesanan = 'SELESAI' THEN 1 END) AS total_pengantaran,
  ROUND(AVG(CASE WHEN p.status_pesanan = 'SELESAI' THEN TIMESTAMPDIFF(MINUTE, p.waktu_pesan, p.waktu_selesai) END), 2) AS rata_menit_antar,
  COALESCE(SUM(CASE WHEN p.status_pesanan = 'SELESAI' THEN p.ongkos_kirim ELSE 0 END), 0) AS total_pendapatan_ongkir
FROM driver d
LEFT JOIN driver dm ON dm.id_driver = d.id_driver_mentor
LEFT JOIN pesanan p ON p.id_driver = d.id_driver
GROUP BY d.id_driver, d.nama_driver, d.jenis_kendaraan, dm.nama_driver, d.status_driver;

-- 4. View Menu Populer (Analisis Penjualan Produk)
CREATE OR REPLACE VIEW vw_menu_populer AS
SELECT
  mn.id_menu,
  m.nama_merchant,
  k.nama_kategori,
  mn.nama_menu,
  mn.harga,
  mn.stok,
  COALESCE(SUM(CASE WHEN p.status_pesanan = 'SELESAI' THEN dp.jumlah ELSE 0 END), 0) AS total_porsi_terjual,
  COALESCE(SUM(CASE WHEN p.status_pesanan = 'SELESAI' THEN dp.subtotal_item ELSE 0 END), 0) AS total_pendapatan_menu
FROM menu mn
JOIN merchant m ON m.id_merchant = mn.id_merchant
JOIN kategori_menu k ON k.id_kategori = mn.id_kategori
LEFT JOIN detail_pesanan dp ON dp.id_menu = mn.id_menu
LEFT JOIN pesanan p ON p.id_pesanan = dp.id_pesanan
GROUP BY mn.id_menu, m.nama_merchant, k.nama_kategori, mn.nama_menu, mn.harga, mn.stok;

-- ============================================================================
-- EXPLAIN SEBELUM INDEKS (jalankan sebelum CREATE INDEX di bawah)
-- ============================================================================
-- (EXPLAIN ada di sql/03_views_indexes.sql)

-- (EXPLAIN ada di sql/03_views_indexes.sql)

-- ============================================================================
-- PENAMBAHAN 4 INDEKS KOMPOSIT
-- ============================================================================
CREATE INDEX idx_pesanan_status_waktu    ON pesanan (status_pesanan, waktu_pesan);
CREATE INDEX idx_pesanan_merchant_waktu  ON pesanan (id_merchant, waktu_pesan);
CREATE INDEX idx_menu_merchant_harga     ON menu (id_merchant, harga);
CREATE INDEX idx_pembayaran_status_metode ON pembayaran (status_bayar, metode_bayar);

-- ============================================================================
-- EXPLAIN SESUDAH INDEKS (bandingkan type, key, rows dengan hasil di atas)
-- ============================================================================
-- (EXPLAIN ada di sql/03_views_indexes.sql)

-- (EXPLAIN ada di sql/03_views_indexes.sql)


-- ============================================================================
-- 04_programmability.sql — Function, Stored Procedure, dan Trigger
-- Database: db_antarrasa (AntarRasa)
-- Isi: 2 Function, 3 Stored Procedure, 6 Trigger
-- ============================================================================

USE db_antarrasa;

DROP FUNCTION IF EXISTS fn_estimasi_ongkir;
DROP FUNCTION IF EXISTS fn_hitung_diskon;
DROP PROCEDURE IF EXISTS sp_buat_pesanan;
DROP PROCEDURE IF EXISTS sp_selesaikan_pesanan;
DROP PROCEDURE IF EXISTS sp_laporan_pendapatan_merchant;
DROP TRIGGER IF EXISTS trg_validasi_stok_menu;
DROP TRIGGER IF EXISTS trg_kurangi_stok_menu;
DROP TRIGGER IF EXISTS trg_catat_log_status;
DROP TRIGGER IF EXISTS trg_kembalikan_stok_batal;
DROP TRIGGER IF EXISTS trg_validasi_mentor_driver;
DROP TRIGGER IF EXISTS trg_validasi_mentor_driver_insert;

DELIMITER $$

-- ----------------------------------------------------------------------------
-- FUNCTION 1: fn_estimasi_ongkir
-- Tarif dasar Rp8.000 (<= 2 km) + Rp2.500 per km tambahan (dibulatkan ke atas)
-- ----------------------------------------------------------------------------
CREATE FUNCTION fn_estimasi_ongkir(p_jarak_km DECIMAL(5,2))
RETURNS DECIMAL(12,2)
DETERMINISTIC
BEGIN
  IF p_jarak_km IS NULL OR p_jarak_km <= 0 THEN
    RETURN 8000.00;
  END IF;
  IF p_jarak_km <= 2.00 THEN
    RETURN 8000.00;
  END IF;
  RETURN 8000.00 + (CEIL(p_jarak_km - 2.00) * 2500.00);
END$$

-- ----------------------------------------------------------------------------
-- FUNCTION 2: fn_hitung_diskon
-- Menghitung nominal potongan promo dengan validasi status, kuota, tanggal,
-- minimal belanja, dan batas maksimal diskon.
-- ----------------------------------------------------------------------------
CREATE FUNCTION fn_hitung_diskon(p_subtotal DECIMAL(12,2), p_id_promo INT)
RETURNS DECIMAL(12,2)
DETERMINISTIC
READS SQL DATA
BEGIN
  DECLARE v_tipe        VARCHAR(10);
  DECLARE v_nilai       DECIMAL(12,2);
  DECLARE v_min_belanja DECIMAL(12,2);
  DECLARE v_maks_diskon DECIMAL(12,2);
  DECLARE v_kuota       INT;
  DECLARE v_mulai       DATE;
  DECLARE v_selesai     DATE;
  DECLARE v_status      VARCHAR(10);
  DECLARE v_diskon      DECIMAL(12,2) DEFAULT 0.00;

  IF p_id_promo IS NULL OR p_subtotal <= 0 THEN
    RETURN 0.00;
  END IF;

  SELECT tipe_diskon, nilai_promo, min_belanja, maks_diskon, kuota, tgl_mulai, tgl_selesai, status_promo
    INTO v_tipe, v_nilai, v_min_belanja, v_maks_diskon, v_kuota, v_mulai, v_selesai, v_status
  FROM promo
  WHERE id_promo = p_id_promo;

  IF v_status = 'AKTIF'
     AND v_kuota > 0
     AND CURRENT_DATE BETWEEN v_mulai AND v_selesai
     AND p_subtotal >= v_min_belanja THEN
    IF v_tipe = 'PERSEN' THEN
      SET v_diskon = ROUND(p_subtotal * (v_nilai / 100.0), 2);
    ELSE
      SET v_diskon = v_nilai;
    END IF;

    IF v_diskon > v_maks_diskon THEN
      SET v_diskon = v_maks_diskon;
    END IF;
    IF v_diskon > p_subtotal THEN
      SET v_diskon = p_subtotal;
    END IF;
  END IF;

  RETURN v_diskon;
END$$

-- ----------------------------------------------------------------------------
-- STORED PROCEDURE 1: sp_buat_pesanan
-- Membuat pesanan, detail_pesanan, pemotongan kuota promo, dan pembayaran
-- secara atomik (START TRANSACTION + COMMIT / ROLLBACK otomatis jika error).
-- ----------------------------------------------------------------------------
CREATE PROCEDURE sp_buat_pesanan(
  IN  p_id_pelanggan   INT,
  IN  p_no_urut_alamat SMALLINT,
  IN  p_id_merchant    INT,
  IN  p_id_menu        INT,
  IN  p_jumlah         INT,
  IN  p_jarak_km       DECIMAL(5,2),
  IN  p_id_promo       INT,
  IN  p_metode_bayar   VARCHAR(20),
  IN  p_catatan        VARCHAR(255),
  OUT p_id_pesanan_out INT,
  OUT p_pesan_out      VARCHAR(200)
)
BEGIN
  DECLARE v_harga      DECIMAL(12,2);
  DECLARE v_merchant_m INT;
  DECLARE v_subtotal   DECIMAL(12,2);
  DECLARE v_diskon     DECIMAL(12,2);
  DECLARE v_ongkir     DECIMAL(12,2);
  DECLARE v_kode       VARCHAR(25);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SET p_id_pesanan_out = NULL;
    SET p_pesan_out = 'Transaksi dibatalkan karena terjadi kesalahan validasi atau stok.';
  END;

  START TRANSACTION;

  SELECT harga, id_merchant
    INTO v_harga, v_merchant_m
  FROM menu
  WHERE id_menu = p_id_menu
  FOR UPDATE;

  IF v_merchant_m <> p_id_merchant THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Menu yang dipilih bukan milik merchant tersebut.';
  END IF;

  SET v_subtotal = v_harga * p_jumlah;
  SET v_diskon   = fn_hitung_diskon(v_subtotal, p_id_promo);
  SET v_ongkir   = fn_estimasi_ongkir(p_jarak_km);
  SET v_kode     = CONCAT('AR-', DATE_FORMAT(NOW(), '%Y%m'), '-', LPAD(FLOOR(RAND() * 9000 + 1000), 4, '0'));

  INSERT INTO pesanan (
    kode_pesanan, id_pelanggan, no_urut_alamat, id_merchant, id_promo,
    jarak_km, subtotal, nilai_diskon, ongkos_kirim, status_pesanan, catatan_pesanan
  ) VALUES (
    v_kode, p_id_pelanggan, p_no_urut_alamat, p_id_merchant,
    CASE WHEN v_diskon > 0 THEN p_id_promo ELSE NULL END,
    p_jarak_km, v_subtotal, v_diskon, v_ongkir, 'MENUNGGU', p_catatan
  );

  SET p_id_pesanan_out = LAST_INSERT_ID();

  INSERT INTO detail_pesanan (id_pesanan, id_menu, jumlah, harga_satuan)
  VALUES (p_id_pesanan_out, p_id_menu, p_jumlah, v_harga);

  IF v_diskon > 0 THEN
    UPDATE promo SET kuota = kuota - 1 WHERE id_promo = p_id_promo;
  END IF;

  INSERT INTO pembayaran (id_pesanan, metode_bayar, jumlah_bayar, waktu_bayar, referensi_trx, status_bayar)
  VALUES (
    p_id_pesanan_out,
    p_metode_bayar,
    (v_subtotal - v_diskon + v_ongkir),
    CASE WHEN p_metode_bayar = 'TUNAI' THEN NULL ELSE NOW() END,
    CONCAT('TRX-', v_kode),
    CASE WHEN p_metode_bayar = 'TUNAI' THEN 'BELUM_BAYAR' ELSE 'LUNAS' END
  );

  COMMIT;
  SET p_pesan_out = CONCAT('Sukses membuat pesanan ', v_kode, ' (total Rp', FORMAT(v_subtotal - v_diskon + v_ongkir, 0), ')');
END$$

-- ----------------------------------------------------------------------------
-- STORED PROCEDURE 2: sp_selesaikan_pesanan
-- Mengubah status DIANTAR -> SELESAI, melunasi pembayaran, membebaskan driver.
-- ----------------------------------------------------------------------------
CREATE PROCEDURE sp_selesaikan_pesanan(
  IN  p_id_pesanan INT,
  OUT p_pesan_out  VARCHAR(150)
)
BEGIN
  DECLARE v_status VARCHAR(20);
  DECLARE v_driver INT;

  SELECT status_pesanan, id_driver
    INTO v_status, v_driver
  FROM pesanan
  WHERE id_pesanan = p_id_pesanan
  FOR UPDATE;

  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pesanan tidak ditemukan.';
  END IF;

  IF v_status <> 'DIANTAR' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Hanya pesanan berstatus DIANTAR yang dapat diselesaikan.';
  END IF;

  UPDATE pesanan
  SET status_pesanan = 'SELESAI',
      waktu_selesai  = NOW()
  WHERE id_pesanan = p_id_pesanan;

  UPDATE pembayaran
  SET status_bayar = 'LUNAS',
      waktu_bayar  = COALESCE(waktu_bayar, NOW())
  WHERE id_pesanan = p_id_pesanan;

  IF v_driver IS NOT NULL THEN
    UPDATE driver SET status_driver = 'TERSEDIA' WHERE id_driver = v_driver;
  END IF;

  SET p_pesan_out = CONCAT('Pesanan ID ', p_id_pesanan, ' berhasil diselesaikan.');
END$$

-- ----------------------------------------------------------------------------
-- STORED PROCEDURE 3: sp_laporan_pendapatan_merchant
-- Rekap penjualan kotor, diskon, dan omzet bersih per merchant pada periode.
-- ----------------------------------------------------------------------------
CREATE PROCEDURE sp_laporan_pendapatan_merchant(
  IN p_tgl_mulai   DATE,
  IN p_tgl_selesai DATE
)
BEGIN
  SELECT
    m.id_merchant,
    m.nama_merchant,
    COUNT(p.id_pesanan)                       AS jumlah_pesanan_selesai,
    COALESCE(SUM(p.subtotal), 0)              AS total_penjualan_kotor,
    COALESCE(SUM(p.nilai_diskon), 0)          AS total_diskon,
    COALESCE(SUM(p.subtotal - p.nilai_diskon), 0) AS total_omzet_bersih
  FROM merchant m
  LEFT JOIN pesanan p
    ON p.id_merchant = m.id_merchant
   AND p.status_pesanan = 'SELESAI'
   AND DATE(p.waktu_pesan) BETWEEN p_tgl_mulai AND p_tgl_selesai
  GROUP BY m.id_merchant, m.nama_merchant
  ORDER BY total_omzet_bersih DESC;
END$$

-- ----------------------------------------------------------------------------
-- TRIGGER 1: Validasi stok dan status menu sebelum item pesanan masuk
-- ----------------------------------------------------------------------------
CREATE TRIGGER trg_validasi_stok_menu
BEFORE INSERT ON detail_pesanan
FOR EACH ROW
BEGIN
  DECLARE v_stok   INT;
  DECLARE v_status VARCHAR(15);

  SELECT stok, status_menu INTO v_stok, v_status
  FROM menu
  WHERE id_menu = NEW.id_menu;

  IF v_status = 'NONAKTIF' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Gagal: menu sedang nonaktif dan tidak dapat dipesan.';
  END IF;

  IF v_stok < NEW.jumlah THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Gagal: stok menu tidak mencukupi jumlah pesanan.';
  END IF;
END$$

-- ----------------------------------------------------------------------------
-- TRIGGER 2: Kurangi stok menu otomatis setelah item pesanan berhasil masuk
-- ----------------------------------------------------------------------------
CREATE TRIGGER trg_kurangi_stok_menu
AFTER INSERT ON detail_pesanan
FOR EACH ROW
BEGIN
  UPDATE menu
  SET stok = stok - NEW.jumlah,
      status_menu = CASE WHEN (stok - NEW.jumlah) = 0 THEN 'HABIS' ELSE status_menu END
  WHERE id_menu = NEW.id_menu;
END$$

-- ----------------------------------------------------------------------------
-- TRIGGER 3: Catat audit log otomatis saat status pesanan berubah
-- ----------------------------------------------------------------------------
CREATE TRIGGER trg_catat_log_status
AFTER UPDATE ON pesanan
FOR EACH ROW
BEGIN
  IF OLD.status_pesanan <> NEW.status_pesanan THEN
    INSERT INTO log_status_pesanan (id_pesanan, status_lama, status_baru, diubah_oleh, waktu_ubah, keterangan)
    VALUES (
      NEW.id_pesanan,
      OLD.status_pesanan,
      NEW.status_pesanan,
      CURRENT_USER(),
      NOW(),
      CONCAT('Status berubah otomatis dari ', OLD.status_pesanan, ' ke ', NEW.status_pesanan)
    );
  END IF;
END$$

-- ----------------------------------------------------------------------------
-- TRIGGER 4: Kembalikan stok menu & kuota promo saat pesanan dibatalkan
-- ----------------------------------------------------------------------------
CREATE TRIGGER trg_kembalikan_stok_batal
AFTER UPDATE ON pesanan
FOR EACH ROW
BEGIN
  IF OLD.status_pesanan <> 'DIBATALKAN' AND NEW.status_pesanan = 'DIBATALKAN' THEN
    UPDATE menu mn
    JOIN detail_pesanan dp ON dp.id_menu = mn.id_menu
    SET mn.stok = mn.stok + dp.jumlah,
        mn.status_menu = 'TERSEDIA'
    WHERE dp.id_pesanan = NEW.id_pesanan;

    IF NEW.id_promo IS NOT NULL THEN
      UPDATE promo
      SET kuota = kuota + 1
      WHERE id_promo = NEW.id_promo;
    END IF;
  END IF;
END$$

-- ----------------------------------------------------------------------------
-- TRIGGER 5: Cegah driver menjadi mentor dirinya sendiri saat UPDATE
-- ----------------------------------------------------------------------------
CREATE TRIGGER trg_validasi_mentor_driver
BEFORE UPDATE ON driver
FOR EACH ROW
BEGIN
  IF NEW.id_driver_mentor IS NOT NULL AND NEW.id_driver_mentor = NEW.id_driver THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Gagal: driver tidak boleh menjadi mentor dirinya sendiri.';
  END IF;
END$$

-- ----------------------------------------------------------------------------
-- TRIGGER 6: Cegah driver menjadi mentor dirinya sendiri saat INSERT (perbaikan Bab 7.3)
-- ----------------------------------------------------------------------------
CREATE TRIGGER trg_validasi_mentor_driver_insert
BEFORE INSERT ON driver
FOR EACH ROW
BEGIN
  IF NEW.id_driver_mentor IS NOT NULL AND NEW.id_driver > 0 AND NEW.id_driver_mentor = NEW.id_driver THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Gagal: driver tidak boleh menjadi mentor dirinya sendiri.';
  END IF;
END$$

DELIMITER ;
