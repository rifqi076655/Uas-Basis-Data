-- ============================================================================
-- 07_security.sql — Manajemen Pengguna & Hak Akses (Least Privilege)
-- Mencakup: 4 user berbeda, GRANT, REVOKE, dan perintah verifikasi SHOW GRANTS
-- Database: db_antarrasa (AntarRasa)
-- Catatan: Kata sandi di bawah hanya untuk simulasi lokal/akademik.
-- ============================================================================

USE db_antarrasa;

DROP USER IF EXISTS 'antarrasa_admin'@'localhost';
DROP USER IF EXISTS 'antarrasa_kasir'@'localhost';
DROP USER IF EXISTS 'antarrasa_manajer'@'localhost';
DROP USER IF EXISTS 'antarrasa_auditor'@'localhost';

-- 1. Membuat 4 akun peran
CREATE USER 'antarrasa_admin'@'localhost'   IDENTIFIED BY 'Admin@AntarRasa2026!';
CREATE USER 'antarrasa_kasir'@'localhost'   IDENTIFIED BY 'Kasir@AntarRasa2026!';
CREATE USER 'antarrasa_manajer'@'localhost' IDENTIFIED BY 'Manajer@AntarRasa2026!';
CREATE USER 'antarrasa_auditor'@'localhost' IDENTIFIED BY 'Auditor@AntarRasa2026!';

-- 2. Administrator: akses penuh beserta GRANT OPTION
GRANT ALL PRIVILEGES ON db_antarrasa.* TO 'antarrasa_admin'@'localhost' WITH GRANT OPTION;

-- 3. Kasir: baca data master, CRUD terbatas pada transaksi (tanpa DELETE), EXECUTE SP/FN
GRANT SELECT ON db_antarrasa.pelanggan         TO 'antarrasa_kasir'@'localhost';
GRANT SELECT ON db_antarrasa.alamat_pelanggan  TO 'antarrasa_kasir'@'localhost';
GRANT SELECT ON db_antarrasa.merchant          TO 'antarrasa_kasir'@'localhost';
GRANT SELECT ON db_antarrasa.merchant_telepon  TO 'antarrasa_kasir'@'localhost';
GRANT SELECT ON db_antarrasa.kategori_menu     TO 'antarrasa_kasir'@'localhost';
GRANT SELECT ON db_antarrasa.menu              TO 'antarrasa_kasir'@'localhost';
GRANT SELECT ON db_antarrasa.driver            TO 'antarrasa_kasir'@'localhost';
GRANT SELECT ON db_antarrasa.promo             TO 'antarrasa_kasir'@'localhost';
GRANT SELECT, INSERT, UPDATE ON db_antarrasa.pesanan        TO 'antarrasa_kasir'@'localhost';
GRANT SELECT, INSERT, UPDATE ON db_antarrasa.detail_pesanan TO 'antarrasa_kasir'@'localhost';
GRANT SELECT, INSERT, UPDATE ON db_antarrasa.pembayaran     TO 'antarrasa_kasir'@'localhost';
GRANT EXECUTE ON PROCEDURE db_antarrasa.sp_buat_pesanan       TO 'antarrasa_kasir'@'localhost';
GRANT EXECUTE ON PROCEDURE db_antarrasa.sp_selesaikan_pesanan TO 'antarrasa_kasir'@'localhost';
GRANT EXECUTE ON FUNCTION  db_antarrasa.fn_estimasi_ongkir    TO 'antarrasa_kasir'@'localhost';
GRANT EXECUTE ON FUNCTION  db_antarrasa.fn_hitung_diskon      TO 'antarrasa_kasir'@'localhost';

-- 4. Manajer: hanya akses view laporan dan SP laporan pendapatan
GRANT SELECT ON db_antarrasa.vw_performa_merchant TO 'antarrasa_manajer'@'localhost';
GRANT SELECT ON db_antarrasa.vw_kinerja_driver    TO 'antarrasa_manajer'@'localhost';
GRANT SELECT ON db_antarrasa.vw_menu_populer      TO 'antarrasa_manajer'@'localhost';
GRANT SELECT ON db_antarrasa.vw_ringkasan_pesanan TO 'antarrasa_manajer'@'localhost';
GRANT EXECUTE ON PROCEDURE db_antarrasa.sp_laporan_pendapatan_merchant TO 'antarrasa_manajer'@'localhost';

-- 5. Auditor: hanya baca log status, pembayaran, dan view ringkasan
GRANT SELECT ON db_antarrasa.log_status_pesanan   TO 'antarrasa_auditor'@'localhost';
GRANT SELECT ON db_antarrasa.pembayaran           TO 'antarrasa_auditor'@'localhost';
GRANT SELECT ON db_antarrasa.vw_ringkasan_pesanan TO 'antarrasa_auditor'@'localhost';

-- Demonstrasi REVOKE: hak DELETE diberikan lalu dicabut demi menjaga integritas audit log
GRANT DELETE ON db_antarrasa.log_status_pesanan TO 'antarrasa_auditor'@'localhost';
REVOKE DELETE ON db_antarrasa.log_status_pesanan FROM 'antarrasa_auditor'@'localhost';

FLUSH PRIVILEGES;

-- Verifikasi hak akses seluruh peran
SHOW GRANTS FOR 'antarrasa_admin'@'localhost';
SHOW GRANTS FOR 'antarrasa_kasir'@'localhost';
SHOW GRANTS FOR 'antarrasa_manajer'@'localhost';
SHOW GRANTS FOR 'antarrasa_auditor'@'localhost';
