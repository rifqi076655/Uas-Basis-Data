-- phpMyAdmin SQL Dump
-- version 5.2.1
-- https://www.phpmyadmin.net/
--
-- Host: 127.0.0.1
-- Waktu pembuatan: 28 Des 2026 pada 16.30
-- Versi server: 10.4.32-MariaDB
-- Versi PHP: 8.2.12

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";


/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

--
-- Database: `db_antarrasa`
--

DELIMITER $$
--
-- Prosedur
--
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_buat_pesanan` (IN `p_id_pelanggan` INT, IN `p_no_urut_alamat` SMALLINT, IN `p_id_merchant` INT, IN `p_id_menu` INT, IN `p_jumlah` INT, IN `p_jarak_km` DECIMAL(5,2), IN `p_id_promo` INT, IN `p_metode_bayar` VARCHAR(20), IN `p_catatan` VARCHAR(255), OUT `p_id_pesanan_out` INT, OUT `p_pesan_out` VARCHAR(200))   BEGIN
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

    -- Trigger trg_validasi_stok_menu & trg_kurangi_stok_menu aktif di sini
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_laporan_pendapatan_merchant` (IN `p_tgl_mulai` DATE, IN `p_tgl_selesai` DATE)   BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_selesaikan_pesanan` (IN `p_id_pesanan` INT, OUT `p_pesan_out` VARCHAR(150))   BEGIN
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

--
-- Fungsi
--
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_estimasi_ongkir` (`p_jarak_km` DECIMAL(5,2)) RETURNS DECIMAL(12,2) DETERMINISTIC BEGIN
    IF p_jarak_km IS NULL OR p_jarak_km <= 0 THEN
        RETURN 8000.00;
    END IF;
    IF p_jarak_km <= 2.00 THEN
        RETURN 8000.00;
    END IF;
    RETURN 8000.00 + (CEIL(p_jarak_km - 2.00) * 2500.00);
END$$

CREATE DEFINER=`root`@`localhost` FUNCTION `fn_hitung_diskon` (`p_subtotal` DECIMAL(12,2), `p_id_promo` INT) RETURNS DECIMAL(12,2) DETERMINISTIC READS SQL DATA BEGIN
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

DELIMITER ;

-- --------------------------------------------------------

--
-- Struktur dari tabel `alamat_pelanggan`
--

CREATE TABLE `alamat_pelanggan` (
  `id_pelanggan` int(11) NOT NULL,
  `no_urut_alamat` smallint(6) NOT NULL,
  `label_alamat` varchar(30) NOT NULL,
  `alamat_lengkap` varchar(255) NOT NULL,
  `kelurahan` varchar(80) NOT NULL,
  `kecamatan` varchar(80) NOT NULL,
  `kode_pos` char(5) NOT NULL,
  `catatan_patokan` varchar(150) DEFAULT NULL,
  `is_utama` tinyint(1) NOT NULL DEFAULT 0
) ;

--
-- Dumping data untuk tabel `alamat_pelanggan`
--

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

-- --------------------------------------------------------

--
-- Struktur dari tabel `detail_pesanan`
--

CREATE TABLE `detail_pesanan` (
  `id_pesanan` int(11) NOT NULL,
  `id_menu` int(11) NOT NULL,
  `jumlah` int(11) NOT NULL,
  `harga_satuan` decimal(12,2) NOT NULL,
  `subtotal_item` decimal(12,2) GENERATED ALWAYS AS (`jumlah` * `harga_satuan`) STORED,
  `catatan_item` varchar(150) DEFAULT NULL
) ;

--
-- Dumping data untuk tabel `detail_pesanan`
--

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
(32, 23, 1, 45000.00, NULL),
(33, 1, 2, 16000.00, '2 porsi soto ayam'),
(35, 3, 2, 18000.00, NULL);

--
-- Trigger `detail_pesanan`
--
DELIMITER $$
CREATE TRIGGER `trg_kurangi_stok_menu` AFTER INSERT ON `detail_pesanan` FOR EACH ROW BEGIN
    UPDATE menu
    SET stok = stok - NEW.jumlah,
        status_menu = CASE WHEN (stok - NEW.jumlah) = 0 THEN 'HABIS' ELSE status_menu END
    WHERE id_menu = NEW.id_menu;
END
$$
DELIMITER ;
DELIMITER $$
CREATE TRIGGER `trg_validasi_stok_menu` BEFORE INSERT ON `detail_pesanan` FOR EACH ROW BEGIN
    DECLARE v_stok INT;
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
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Struktur dari tabel `driver`
--

CREATE TABLE `driver` (
  `id_driver` int(11) NOT NULL,
  `id_driver_mentor` int(11) DEFAULT NULL,
  `nama_driver` varchar(100) NOT NULL,
  `no_hp` varchar(20) NOT NULL,
  `plat_nomor` varchar(15) NOT NULL,
  `jenis_kendaraan` enum('MOTOR','SEPEDA_LISTRIK','MOBIL') NOT NULL DEFAULT 'MOTOR',
  `status_driver` enum('TERSEDIA','MENGANTAR','OFFLINE') NOT NULL DEFAULT 'TERSEDIA',
  `rating_rata` decimal(3,2) NOT NULL DEFAULT 5.00,
  `tgl_gabung` date NOT NULL DEFAULT curdate()
) ;

--
-- Dumping data untuk tabel `driver`
--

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

--
-- Trigger `driver`
--
DELIMITER $$
CREATE TRIGGER `trg_validasi_mentor_driver` BEFORE UPDATE ON `driver` FOR EACH ROW BEGIN
    IF NEW.id_driver_mentor IS NOT NULL AND NEW.id_driver_mentor = NEW.id_driver THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Gagal: driver tidak boleh menjadi mentor dirinya sendiri.';
    END IF;
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Struktur dari tabel `kategori_menu`
--

CREATE TABLE `kategori_menu` (
  `id_kategori` int(11) NOT NULL,
  `nama_kategori` varchar(60) NOT NULL,
  `deskripsi` varchar(200) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Master kategori makanan dan minuman';

--
-- Dumping data untuk tabel `kategori_menu`
--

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
(10, 'Roti & Dessert', 'Roti bakar, kue manis, dan hidangan penutup');

-- --------------------------------------------------------

--
-- Struktur dari tabel `log_status_pesanan`
--

CREATE TABLE `log_status_pesanan` (
  `id_log` bigint(20) NOT NULL,
  `id_pesanan` int(11) NOT NULL,
  `status_lama` varchar(20) DEFAULT NULL,
  `status_baru` varchar(20) NOT NULL,
  `diubah_oleh` varchar(100) NOT NULL DEFAULT 'SYSTEM',
  `waktu_ubah` datetime NOT NULL DEFAULT current_timestamp(),
  `keterangan` varchar(255) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Audit log perubahan status pesanan yang diisi oleh trigger';

--
-- Dumping data untuk tabel `log_status_pesanan`
--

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
(16, 30, 'DIANTAR', 'SELESAI', 'DRIVER', '2026-12-15 19:55:00', 'Selesai'),
(17, 35, 'MENUNGGU', 'DIBATALKAN', 'root@localhost', '2026-12-22 12:04:51', 'Status berubah otomatis dari MENUNGGU ke DIBATALKAN');

-- --------------------------------------------------------

--
-- Struktur dari tabel `menu`
--

CREATE TABLE `menu` (
  `id_menu` int(11) NOT NULL,
  `id_merchant` int(11) NOT NULL,
  `id_kategori` int(11) NOT NULL,
  `nama_menu` varchar(120) NOT NULL,
  `deskripsi` varchar(255) DEFAULT NULL,
  `harga` decimal(12,2) NOT NULL,
  `stok` int(11) NOT NULL DEFAULT 0,
  `status_menu` enum('TERSEDIA','HABIS','NONAKTIF') NOT NULL DEFAULT 'TERSEDIA'
) ;

--
-- Dumping data untuk tabel `menu`
--

INSERT INTO `menu` (`id_menu`, `id_merchant`, `id_kategori`, `nama_menu`, `deskripsi`, `harga`, `stok`, `status_menu`) VALUES
(1, 1, 9, 'Soto Ayam Kampung', 'Soto bening kuah gurih dengan suwiran ayam kampung', 16000.00, 43, 'TERSEDIA'),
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

-- --------------------------------------------------------

--
-- Struktur dari tabel `merchant`
--

CREATE TABLE `merchant` (
  `id_merchant` int(11) NOT NULL,
  `nama_merchant` varchar(120) NOT NULL,
  `alamat_jalan` varchar(200) NOT NULL,
  `kecamatan` varchar(80) NOT NULL,
  `kode_pos` char(5) NOT NULL,
  `jam_buka` time NOT NULL DEFAULT '08:00:00',
  `jam_tutup` time NOT NULL DEFAULT '21:00:00',
  `rating_rata` decimal(3,2) NOT NULL DEFAULT 0.00,
  `status_buka` enum('BUKA','TUTUP','SUSPEND') NOT NULL DEFAULT 'BUKA',
  `tgl_gabung` date NOT NULL DEFAULT curdate()
) ;

--
-- Dumping data untuk tabel `merchant`
--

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

-- --------------------------------------------------------

--
-- Struktur dari tabel `merchant_telepon`
--

CREATE TABLE `merchant_telepon` (
  `id_merchant` int(11) NOT NULL,
  `no_telepon` varchar(20) NOT NULL,
  `jenis_kontak` enum('KASIR','WHATSAPP','ADMIN','CABANG') NOT NULL DEFAULT 'KASIR'
) ;

--
-- Dumping data untuk tabel `merchant_telepon`
--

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

-- --------------------------------------------------------

--
-- Struktur dari tabel `pelanggan`
--

CREATE TABLE `pelanggan` (
  `id_pelanggan` int(11) NOT NULL,
  `nama_lengkap` varchar(100) NOT NULL,
  `email` varchar(120) NOT NULL,
  `no_hp` varchar(20) NOT NULL,
  `password_hash` varchar(255) NOT NULL,
  `tgl_daftar` date NOT NULL DEFAULT curdate(),
  `status_akun` enum('AKTIF','NONAKTIF') NOT NULL DEFAULT 'AKTIF'
) ;

--
-- Dumping data untuk tabel `pelanggan`
--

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

-- --------------------------------------------------------

--
-- Struktur dari tabel `pembayaran`
--

CREATE TABLE `pembayaran` (
  `id_pembayaran` int(11) NOT NULL,
  `id_pesanan` int(11) NOT NULL,
  `metode_bayar` enum('TUNAI','QRIS','EWALLET','TRANSFER_BANK','DEBIT') NOT NULL,
  `jumlah_bayar` decimal(12,2) NOT NULL,
  `waktu_bayar` datetime DEFAULT NULL,
  `referensi_trx` varchar(60) DEFAULT NULL,
  `status_bayar` enum('BELUM_BAYAR','LUNAS','GAGAL','REFUND') NOT NULL DEFAULT 'BELUM_BAYAR'
) ;

--
-- Dumping data untuk tabel `pembayaran`
--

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
(32, 32, 'QRIS', 53000.00, NULL, 'TRX-AR-0032', 'BELUM_BAYAR'),
(33, 33, 'QRIS', 36800.00, '2026-12-22 12:04:50', 'TRX-T01-QRIS', 'LUNAS'),
(34, 35, 'EWALLET', 41500.00, '2026-12-22 12:04:51', 'TRX-AR-202612-7116', 'LUNAS');

-- --------------------------------------------------------

--
-- Struktur dari tabel `pesanan`
--

CREATE TABLE `pesanan` (
  `id_pesanan` int(11) NOT NULL,
  `kode_pesanan` varchar(25) NOT NULL,
  `id_pelanggan` int(11) NOT NULL,
  `no_urut_alamat` smallint(6) NOT NULL,
  `id_merchant` int(11) NOT NULL,
  `id_driver` int(11) DEFAULT NULL,
  `id_promo` int(11) DEFAULT NULL,
  `waktu_pesan` datetime NOT NULL DEFAULT current_timestamp(),
  `waktu_selesai` datetime DEFAULT NULL,
  `jarak_km` decimal(5,2) NOT NULL DEFAULT 1.00,
  `subtotal` decimal(12,2) NOT NULL DEFAULT 0.00,
  `nilai_diskon` decimal(12,2) NOT NULL DEFAULT 0.00,
  `ongkos_kirim` decimal(12,2) NOT NULL DEFAULT 8000.00,
  `total_bayar` decimal(12,2) GENERATED ALWAYS AS (`subtotal` - `nilai_diskon` + `ongkos_kirim`) STORED,
  `status_pesanan` enum('MENUNGGU','DIPROSES','DIANTAR','SELESAI','DIBATALKAN') NOT NULL DEFAULT 'MENUNGGU',
  `catatan_pesanan` varchar(255) DEFAULT NULL
) ;

--
-- Dumping data untuk tabel `pesanan`
--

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
(32, 'AR-202612-032', 4, 1, 11, 7, NULL, '2026-12-22 11:05:00', NULL, 1.80, 45000.00, 0.00, 8000.00, 'DIPROSES', 'Harap tanpa wijen'),
(33, 'AR-TRX-T01', 1, 1, 1, 1, 1, '2026-12-22 12:04:50', NULL, 1.50, 32000.00, 3200.00, 8000.00, 'MENUNGGU', 'Uji transaksi T1 COMMIT'),
(35, 'AR-202612-7116', 3, 1, 2, NULL, 2, '2026-12-22 12:04:51', NULL, 2.50, 36000.00, 5000.00, 10500.00, 'DIBATALKAN', 'Uji SP buat pesanan');

--
-- Trigger `pesanan`
--
DELIMITER $$
CREATE TRIGGER `trg_catat_log_status` AFTER UPDATE ON `pesanan` FOR EACH ROW BEGIN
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
END
$$
DELIMITER ;
DELIMITER $$
CREATE TRIGGER `trg_kembalikan_stok_batal` AFTER UPDATE ON `pesanan` FOR EACH ROW BEGIN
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
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Struktur dari tabel `promo`
--

CREATE TABLE `promo` (
  `id_promo` int(11) NOT NULL,
  `kode_promo` varchar(30) NOT NULL,
  `nama_promo` varchar(100) NOT NULL,
  `tipe_diskon` enum('PERSEN','NOMINAL') NOT NULL,
  `nilai_promo` decimal(12,2) NOT NULL,
  `min_belanja` decimal(12,2) NOT NULL DEFAULT 0.00,
  `maks_diskon` decimal(12,2) NOT NULL,
  `kuota` int(11) NOT NULL DEFAULT 100,
  `tgl_mulai` date NOT NULL,
  `tgl_selesai` date NOT NULL,
  `status_promo` enum('AKTIF','NONAKTIF') NOT NULL DEFAULT 'AKTIF'
) ;

--
-- Dumping data untuk tabel `promo`
--

INSERT INTO `promo` (`id_promo`, `kode_promo`, `nama_promo`, `tipe_diskon`, `nilai_promo`, `min_belanja`, `maks_diskon`, `kuota`, `tgl_mulai`, `tgl_selesai`, `status_promo`) VALUES
(1, 'HEMAT10', 'Diskon 10% Semua Menu', 'PERSEN', 10.00, 30000.00, 15000.00, 99, '2026-09-01', '2026-12-31', 'AKTIF'),
(2, 'MAKAN5K', 'Potongan Langsung Rp5.000', 'NOMINAL', 5000.00, 25000.00, 5000.00, 150, '2026-09-01', '2026-12-31', 'AKTIF'),
(3, 'WEEKEND20', 'Diskon Akhir Pekan 20%', 'PERSEN', 20.00, 50000.00, 20000.00, 80, '2026-10-01', '2026-12-31', 'AKTIF'),
(4, 'GRATISONGKIR', 'Potongan Ongkir Rp8.000', 'NOMINAL', 8000.00, 35000.00, 8000.00, 200, '2026-09-15', '2026-12-31', 'AKTIF'),
(5, 'KAMPUS15', 'Spesial Mahasiswa 15%', 'PERSEN', 15.00, 20000.00, 12000.00, 120, '2026-10-01', '2026-12-31', 'AKTIF'),
(6, 'GEPREK7K', 'Diskon Pedas Rp7.000', 'NOMINAL', 7000.00, 35000.00, 7000.00, 60, '2026-10-10', '2026-12-31', 'AKTIF'),
(7, 'GAJIAN25', 'Promo Tanggal Tua-Muda 25%', 'PERSEN', 25.00, 75000.00, 25000.00, 40, '2026-11-25', '2026-12-31', 'AKTIF'),
(8, 'KOPI10K', 'Ngopi Sore Potongan Rp10K', 'NOMINAL', 10000.00, 40000.00, 10000.00, 50, '2026-11-01', '2026-12-31', 'AKTIF'),
(9, 'TAHUNBARU30', 'Promo Akhir Tahun 30%', 'PERSEN', 30.00, 100000.00, 30000.00, 30, '2026-12-20', '2027-01-05', 'AKTIF'),
(10, 'FLASHOLD', 'Promo Kilat (Berakhir)', 'NOMINAL', 6000.00, 20000.00, 6000.00, 0, '2026-08-01', '2026-08-31', 'NONAKTIF');

-- --------------------------------------------------------

--
-- Stand-in struktur untuk tampilan `vw_kinerja_driver`
-- (Lihat di bawah untuk tampilan aktual)
--
CREATE TABLE `vw_kinerja_driver` (
`id_driver` int(11)
,`nama_driver` varchar(100)
,`jenis_kendaraan` enum('MOTOR','SEPEDA_LISTRIK','MOBIL')
,`nama_mentor` varchar(100)
,`status_driver` enum('TERSEDIA','MENGANTAR','OFFLINE')
,`total_pengantaran` bigint(21)
,`rata_menit_antar` decimal(23,2)
,`total_pendapatan_ongkir` decimal(34,2)
);

-- --------------------------------------------------------

--
-- Stand-in struktur untuk tampilan `vw_menu_populer`
-- (Lihat di bawah untuk tampilan aktual)
--
CREATE TABLE `vw_menu_populer` (
`id_menu` int(11)
,`nama_merchant` varchar(120)
,`nama_kategori` varchar(60)
,`nama_menu` varchar(120)
,`harga` decimal(12,2)
,`stok` int(11)
,`total_porsi_terjual` decimal(32,0)
,`total_pendapatan_menu` decimal(34,2)
);

-- --------------------------------------------------------

--
-- Stand-in struktur untuk tampilan `vw_performa_merchant`
-- (Lihat di bawah untuk tampilan aktual)
--
CREATE TABLE `vw_performa_merchant` (
`id_merchant` int(11)
,`nama_merchant` varchar(120)
,`kecamatan` varchar(80)
,`rating_rata` decimal(3,2)
,`pesanan_selesai` bigint(21)
,`pesanan_batal` bigint(21)
,`total_omzet_bersih` decimal(35,2)
);

-- --------------------------------------------------------

--
-- Stand-in struktur untuk tampilan `vw_ringkasan_pesanan`
-- (Lihat di bawah untuk tampilan aktual)
--
CREATE TABLE `vw_ringkasan_pesanan` (
`id_pesanan` int(11)
,`kode_pesanan` varchar(25)
,`nama_pelanggan` varchar(100)
,`label_alamat` varchar(30)
,`alamat_kirim` varchar(337)
,`nama_merchant` varchar(120)
,`nama_driver` varchar(100)
,`kode_promo` varchar(30)
,`waktu_pesan` datetime
,`waktu_selesai` datetime
,`lama_antar_menit` bigint(21)
,`subtotal` decimal(12,2)
,`nilai_diskon` decimal(12,2)
,`ongkos_kirim` decimal(12,2)
,`total_bayar` decimal(12,2)
,`status_pesanan` enum('MENUNGGU','DIPROSES','DIANTAR','SELESAI','DIBATALKAN')
,`metode_bayar` enum('TUNAI','QRIS','EWALLET','TRANSFER_BANK','DEBIT')
,`status_bayar` enum('BELUM_BAYAR','LUNAS','GAGAL','REFUND')
);

-- --------------------------------------------------------

--
-- Struktur untuk view `vw_kinerja_driver`
--
DROP TABLE IF EXISTS `vw_kinerja_driver`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vw_kinerja_driver`  AS SELECT `d`.`id_driver` AS `id_driver`, `d`.`nama_driver` AS `nama_driver`, `d`.`jenis_kendaraan` AS `jenis_kendaraan`, `dm`.`nama_driver` AS `nama_mentor`, `d`.`status_driver` AS `status_driver`, count(case when `p`.`status_pesanan` = 'SELESAI' then 1 end) AS `total_pengantaran`, round(avg(case when `p`.`status_pesanan` = 'SELESAI' then timestampdiff(MINUTE,`p`.`waktu_pesan`,`p`.`waktu_selesai`) end),2) AS `rata_menit_antar`, coalesce(sum(case when `p`.`status_pesanan` = 'SELESAI' then `p`.`ongkos_kirim` else 0 end),0) AS `total_pendapatan_ongkir` FROM ((`driver` `d` left join `driver` `dm` on(`dm`.`id_driver` = `d`.`id_driver_mentor`)) left join `pesanan` `p` on(`p`.`id_driver` = `d`.`id_driver`)) GROUP BY `d`.`id_driver`, `d`.`nama_driver`, `d`.`jenis_kendaraan`, `dm`.`nama_driver`, `d`.`status_driver` ;

-- --------------------------------------------------------

--
-- Struktur untuk view `vw_menu_populer`
--
DROP TABLE IF EXISTS `vw_menu_populer`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vw_menu_populer`  AS SELECT `mn`.`id_menu` AS `id_menu`, `m`.`nama_merchant` AS `nama_merchant`, `k`.`nama_kategori` AS `nama_kategori`, `mn`.`nama_menu` AS `nama_menu`, `mn`.`harga` AS `harga`, `mn`.`stok` AS `stok`, coalesce(sum(case when `p`.`status_pesanan` = 'SELESAI' then `dp`.`jumlah` else 0 end),0) AS `total_porsi_terjual`, coalesce(sum(case when `p`.`status_pesanan` = 'SELESAI' then `dp`.`subtotal_item` else 0 end),0) AS `total_pendapatan_menu` FROM ((((`menu` `mn` join `merchant` `m` on(`m`.`id_merchant` = `mn`.`id_merchant`)) join `kategori_menu` `k` on(`k`.`id_kategori` = `mn`.`id_kategori`)) left join `detail_pesanan` `dp` on(`dp`.`id_menu` = `mn`.`id_menu`)) left join `pesanan` `p` on(`p`.`id_pesanan` = `dp`.`id_pesanan`)) GROUP BY `mn`.`id_menu`, `m`.`nama_merchant`, `k`.`nama_kategori`, `mn`.`nama_menu`, `mn`.`harga`, `mn`.`stok` ;

-- --------------------------------------------------------

--
-- Struktur untuk view `vw_performa_merchant`
--
DROP TABLE IF EXISTS `vw_performa_merchant`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vw_performa_merchant`  AS SELECT `m`.`id_merchant` AS `id_merchant`, `m`.`nama_merchant` AS `nama_merchant`, `m`.`kecamatan` AS `kecamatan`, `m`.`rating_rata` AS `rating_rata`, count(distinct case when `p`.`status_pesanan` = 'SELESAI' then `p`.`id_pesanan` end) AS `pesanan_selesai`, count(distinct case when `p`.`status_pesanan` = 'DIBATALKAN' then `p`.`id_pesanan` end) AS `pesanan_batal`, coalesce(sum(case when `p`.`status_pesanan` = 'SELESAI' then `p`.`subtotal` - `p`.`nilai_diskon` else 0 end),0) AS `total_omzet_bersih` FROM (`merchant` `m` left join `pesanan` `p` on(`p`.`id_merchant` = `m`.`id_merchant`)) GROUP BY `m`.`id_merchant`, `m`.`nama_merchant`, `m`.`kecamatan`, `m`.`rating_rata` ;

-- --------------------------------------------------------

--
-- Struktur untuk view `vw_ringkasan_pesanan`
--
DROP TABLE IF EXISTS `vw_ringkasan_pesanan`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vw_ringkasan_pesanan`  AS SELECT `p`.`id_pesanan` AS `id_pesanan`, `p`.`kode_pesanan` AS `kode_pesanan`, `pl`.`nama_lengkap` AS `nama_pelanggan`, `ap`.`label_alamat` AS `label_alamat`, concat(`ap`.`alamat_lengkap`,', ',`ap`.`kecamatan`) AS `alamat_kirim`, `m`.`nama_merchant` AS `nama_merchant`, coalesce(`d`.`nama_driver`,'Belum Ditugaskan') AS `nama_driver`, `pr`.`kode_promo` AS `kode_promo`, `p`.`waktu_pesan` AS `waktu_pesan`, `p`.`waktu_selesai` AS `waktu_selesai`, timestampdiff(MINUTE,`p`.`waktu_pesan`,`p`.`waktu_selesai`) AS `lama_antar_menit`, `p`.`subtotal` AS `subtotal`, `p`.`nilai_diskon` AS `nilai_diskon`, `p`.`ongkos_kirim` AS `ongkos_kirim`, `p`.`total_bayar` AS `total_bayar`, `p`.`status_pesanan` AS `status_pesanan`, `pb`.`metode_bayar` AS `metode_bayar`, `pb`.`status_bayar` AS `status_bayar` FROM ((((((`pesanan` `p` join `pelanggan` `pl` on(`pl`.`id_pelanggan` = `p`.`id_pelanggan`)) join `alamat_pelanggan` `ap` on(`ap`.`id_pelanggan` = `p`.`id_pelanggan` and `ap`.`no_urut_alamat` = `p`.`no_urut_alamat`)) join `merchant` `m` on(`m`.`id_merchant` = `p`.`id_merchant`)) left join `driver` `d` on(`d`.`id_driver` = `p`.`id_driver`)) left join `promo` `pr` on(`pr`.`id_promo` = `p`.`id_promo`)) left join `pembayaran` `pb` on(`pb`.`id_pesanan` = `p`.`id_pesanan`)) ;

--
-- Indexes for dumped tables
--

--
-- Indeks untuk tabel `alamat_pelanggan`
--
ALTER TABLE `alamat_pelanggan`
  ADD PRIMARY KEY (`id_pelanggan`,`no_urut_alamat`);

--
-- Indeks untuk tabel `detail_pesanan`
--
ALTER TABLE `detail_pesanan`
  ADD PRIMARY KEY (`id_pesanan`,`id_menu`),
  ADD KEY `fk_detail_menu` (`id_menu`);

--
-- Indeks untuk tabel `driver`
--
ALTER TABLE `driver`
  ADD PRIMARY KEY (`id_driver`),
  ADD UNIQUE KEY `uq_driver_no_hp` (`no_hp`),
  ADD UNIQUE KEY `uq_driver_plat` (`plat_nomor`),
  ADD KEY `fk_driver_mentor` (`id_driver_mentor`);

--
-- Indeks untuk tabel `kategori_menu`
--
ALTER TABLE `kategori_menu`
  ADD PRIMARY KEY (`id_kategori`),
  ADD UNIQUE KEY `uq_kategori_nama` (`nama_kategori`);

--
-- Indeks untuk tabel `log_status_pesanan`
--
ALTER TABLE `log_status_pesanan`
  ADD PRIMARY KEY (`id_log`),
  ADD KEY `fk_log_pesanan` (`id_pesanan`);

--
-- Indeks untuk tabel `menu`
--
ALTER TABLE `menu`
  ADD PRIMARY KEY (`id_menu`),
  ADD UNIQUE KEY `uq_menu_merchant_nama` (`id_merchant`,`nama_menu`),
  ADD KEY `fk_menu_kategori` (`id_kategori`),
  ADD KEY `idx_menu_merchant_harga` (`id_merchant`,`harga`);

--
-- Indeks untuk tabel `merchant`
--
ALTER TABLE `merchant`
  ADD PRIMARY KEY (`id_merchant`);

--
-- Indeks untuk tabel `merchant_telepon`
--
ALTER TABLE `merchant_telepon`
  ADD PRIMARY KEY (`id_merchant`,`no_telepon`);

--
-- Indeks untuk tabel `pelanggan`
--
ALTER TABLE `pelanggan`
  ADD PRIMARY KEY (`id_pelanggan`),
  ADD UNIQUE KEY `uq_pelanggan_email` (`email`),
  ADD UNIQUE KEY `uq_pelanggan_no_hp` (`no_hp`);

--
-- Indeks untuk tabel `pembayaran`
--
ALTER TABLE `pembayaran`
  ADD PRIMARY KEY (`id_pembayaran`),
  ADD UNIQUE KEY `uq_pembayaran_pesanan` (`id_pesanan`),
  ADD UNIQUE KEY `uq_pembayaran_ref` (`referensi_trx`),
  ADD KEY `idx_pembayaran_status_metode` (`status_bayar`,`metode_bayar`);

--
-- Indeks untuk tabel `pesanan`
--
ALTER TABLE `pesanan`
  ADD PRIMARY KEY (`id_pesanan`),
  ADD UNIQUE KEY `uq_pesanan_kode` (`kode_pesanan`),
  ADD KEY `fk_pesanan_alamat` (`id_pelanggan`,`no_urut_alamat`),
  ADD KEY `fk_pesanan_driver` (`id_driver`),
  ADD KEY `fk_pesanan_promo` (`id_promo`),
  ADD KEY `idx_pesanan_status_waktu` (`status_pesanan`,`waktu_pesan`),
  ADD KEY `idx_pesanan_merchant_waktu` (`id_merchant`,`waktu_pesan`);

--
-- Indeks untuk tabel `promo`
--
ALTER TABLE `promo`
  ADD PRIMARY KEY (`id_promo`),
  ADD UNIQUE KEY `uq_promo_kode` (`kode_promo`);

--
-- AUTO_INCREMENT untuk tabel yang dibuang
--

--
-- AUTO_INCREMENT untuk tabel `driver`
--
ALTER TABLE `driver`
  MODIFY `id_driver` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT untuk tabel `kategori_menu`
--
ALTER TABLE `kategori_menu`
  MODIFY `id_kategori` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=11;

--
-- AUTO_INCREMENT untuk tabel `log_status_pesanan`
--
ALTER TABLE `log_status_pesanan`
  MODIFY `id_log` bigint(20) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=18;

--
-- AUTO_INCREMENT untuk tabel `menu`
--
ALTER TABLE `menu`
  MODIFY `id_menu` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT untuk tabel `merchant`
--
ALTER TABLE `merchant`
  MODIFY `id_merchant` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT untuk tabel `pelanggan`
--
ALTER TABLE `pelanggan`
  MODIFY `id_pelanggan` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT untuk tabel `pembayaran`
--
ALTER TABLE `pembayaran`
  MODIFY `id_pembayaran` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT untuk tabel `pesanan`
--
ALTER TABLE `pesanan`
  MODIFY `id_pesanan` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT untuk tabel `promo`
--
ALTER TABLE `promo`
  MODIFY `id_promo` int(11) NOT NULL AUTO_INCREMENT;

--
-- Ketidakleluasaan untuk tabel pelimpahan (Dumped Tables)
--

--
-- Ketidakleluasaan untuk tabel `alamat_pelanggan`
--
ALTER TABLE `alamat_pelanggan`
  ADD CONSTRAINT `fk_alamat_pelanggan` FOREIGN KEY (`id_pelanggan`) REFERENCES `pelanggan` (`id_pelanggan`) ON DELETE CASCADE ON UPDATE CASCADE;

--
-- Ketidakleluasaan untuk tabel `detail_pesanan`
--
ALTER TABLE `detail_pesanan`
  ADD CONSTRAINT `fk_detail_menu` FOREIGN KEY (`id_menu`) REFERENCES `menu` (`id_menu`) ON UPDATE CASCADE,
  ADD CONSTRAINT `fk_detail_pesanan` FOREIGN KEY (`id_pesanan`) REFERENCES `pesanan` (`id_pesanan`) ON DELETE CASCADE ON UPDATE CASCADE;

--
-- Ketidakleluasaan untuk tabel `driver`
--
ALTER TABLE `driver`
  ADD CONSTRAINT `fk_driver_mentor` FOREIGN KEY (`id_driver_mentor`) REFERENCES `driver` (`id_driver`) ON DELETE SET NULL ON UPDATE CASCADE;

--
-- Ketidakleluasaan untuk tabel `log_status_pesanan`
--
ALTER TABLE `log_status_pesanan`
  ADD CONSTRAINT `fk_log_pesanan` FOREIGN KEY (`id_pesanan`) REFERENCES `pesanan` (`id_pesanan`) ON DELETE CASCADE ON UPDATE CASCADE;

--
-- Ketidakleluasaan untuk tabel `menu`
--
ALTER TABLE `menu`
  ADD CONSTRAINT `fk_menu_kategori` FOREIGN KEY (`id_kategori`) REFERENCES `kategori_menu` (`id_kategori`) ON UPDATE CASCADE,
  ADD CONSTRAINT `fk_menu_merchant` FOREIGN KEY (`id_merchant`) REFERENCES `merchant` (`id_merchant`) ON DELETE CASCADE ON UPDATE CASCADE;

--
-- Ketidakleluasaan untuk tabel `merchant_telepon`
--
ALTER TABLE `merchant_telepon`
  ADD CONSTRAINT `fk_merchant_telp_merchant` FOREIGN KEY (`id_merchant`) REFERENCES `merchant` (`id_merchant`) ON DELETE CASCADE ON UPDATE CASCADE;

--
-- Ketidakleluasaan untuk tabel `pembayaran`
--
ALTER TABLE `pembayaran`
  ADD CONSTRAINT `fk_pembayaran_pesanan` FOREIGN KEY (`id_pesanan`) REFERENCES `pesanan` (`id_pesanan`) ON DELETE CASCADE ON UPDATE CASCADE;

--
-- Ketidakleluasaan untuk tabel `pesanan`
--
ALTER TABLE `pesanan`
  ADD CONSTRAINT `fk_pesanan_alamat` FOREIGN KEY (`id_pelanggan`,`no_urut_alamat`) REFERENCES `alamat_pelanggan` (`id_pelanggan`, `no_urut_alamat`) ON UPDATE CASCADE,
  ADD CONSTRAINT `fk_pesanan_driver` FOREIGN KEY (`id_driver`) REFERENCES `driver` (`id_driver`) ON DELETE SET NULL ON UPDATE CASCADE,
  ADD CONSTRAINT `fk_pesanan_merchant` FOREIGN KEY (`id_merchant`) REFERENCES `merchant` (`id_merchant`) ON UPDATE CASCADE,
  ADD CONSTRAINT `fk_pesanan_pelanggan` FOREIGN KEY (`id_pelanggan`) REFERENCES `pelanggan` (`id_pelanggan`) ON UPDATE CASCADE,
  ADD CONSTRAINT `fk_pesanan_promo` FOREIGN KEY (`id_promo`) REFERENCES `promo` (`id_promo`) ON DELETE SET NULL ON UPDATE CASCADE;
COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
