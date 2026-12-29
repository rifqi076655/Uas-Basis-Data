-- ============================================================================
-- 06_transactions.sql — Skenario Transaksi (COMMIT, SAVEPOINT, ROLLBACK)
--                       dan Panduan Simulasi Konkurensi (Deadlock & Dirty Read)
-- Database: db_antarrasa (AntarRasa)
-- PERINGATAN: Jalankan secara manual saat demo/pengujian agar data awal bersih
--             tidak tercampur permanen (hapus data uji setelah selesai demo).
-- ============================================================================

USE db_antarrasa;

-- ============================================================================
-- SKENARIO T1: Pemesanan Atomik Berhasil (COMMIT)
-- Efek: Pesanan AR-TRX-T01 tersimpan, stok menu 1 berkurang 2 (45 -> 43),
--       kuota promo HEMAT10 berkurang 1 (100 -> 99).
-- ============================================================================
SELECT id_menu, nama_menu, stok FROM menu WHERE id_menu = 1;
SELECT id_promo, kode_promo, kuota FROM promo WHERE id_promo = 1;

START TRANSACTION;

INSERT INTO pesanan (
  kode_pesanan, id_pelanggan, no_urut_alamat, id_merchant, id_driver, id_promo,
  jarak_km, subtotal, nilai_diskon, ongkos_kirim, status_pesanan, catatan_pesanan
) VALUES (
  'AR-TRX-T01', 1, 1, 1, 1, 1,
  1.50, 32000.00, 3200.00, 8000.00, 'MENUNGGU', 'Uji transaksi T1 COMMIT'
);

SET @id_t1 = LAST_INSERT_ID();

INSERT INTO detail_pesanan (id_pesanan, id_menu, jumlah, harga_satuan, catatan_item)
VALUES (@id_t1, 1, 2, 16000.00, '2 porsi soto ayam');

UPDATE promo SET kuota = kuota - 1 WHERE id_promo = 1;

INSERT INTO pembayaran (id_pesanan, metode_bayar, jumlah_bayar, waktu_bayar, referensi_trx, status_bayar)
VALUES (@id_t1, 'QRIS', 36800.00, NOW(), 'TRX-T01-QRIS', 'LUNAS');

COMMIT;

SELECT id_menu, nama_menu, stok FROM menu WHERE id_menu = 1;
SELECT id_promo, kode_promo, kuota FROM promo WHERE id_promo = 1;

-- ============================================================================
-- SKENARIO T2: Pembatalan Parsial dengan SAVEPOINT & ROLLBACK
-- Efek: Item ke-2 dibatalkan lewat ROLLBACK TO sp_item1, lalu seluruh transaksi
--       dibatalkan lewat ROLLBACK. Tidak ada baris tersimpan & stok tetap.
-- ============================================================================
START TRANSACTION;

INSERT INTO pesanan (
  kode_pesanan, id_pelanggan, no_urut_alamat, id_merchant,
  jarak_km, subtotal, nilai_diskon, ongkos_kirim, status_pesanan, catatan_pesanan
) VALUES (
  'AR-TRX-T02', 2, 1, 1,
  1.20, 16000.00, 0.00, 8000.00, 'MENUNGGU', 'Uji transaksi T2 SAVEPOINT'
);

SET @id_t2 = LAST_INSERT_ID();

INSERT INTO detail_pesanan (id_pesanan, id_menu, jumlah, harga_satuan)
VALUES (@id_t2, 1, 1, 16000.00);

SAVEPOINT sp_item1;

INSERT INTO detail_pesanan (id_pesanan, id_menu, jumlah, harga_satuan)
VALUES (@id_t2, 2, 1, 22000.00);

-- Batal hanya penambahan item ke-2
ROLLBACK TO SAVEPOINT sp_item1;

-- Batal seluruh transaksi
ROLLBACK;

-- Bukti: 0 baris ditemukan untuk AR-TRX-T02
SELECT * FROM pesanan WHERE kode_pesanan = 'AR-TRX-T02';

-- ============================================================================
-- SKENARIO T3: Uji Stored Procedure + Pembatalan + Audit Log Otomatis
-- ============================================================================
CALL sp_buat_pesanan(3, 1, 2, 3, 2, 2.50, 2, 'EWALLET', 'Uji SP buat pesanan', @id_t3, @pesan_t3);
SELECT @id_t3 AS id_pesanan_baru, @pesan_t3 AS pesan;

-- Ubah ke DIBATALKAN -> trg_catat_log_status & trg_kembalikan_stok_batal aktif
UPDATE pesanan SET status_pesanan = 'DIBATALKAN' WHERE id_pesanan = @id_t3;

SELECT * FROM log_status_pesanan WHERE id_pesanan = @id_t3;
SELECT id_menu, stok FROM menu WHERE id_menu = 3;
SELECT id_promo, kuota FROM promo WHERE id_promo = 2;

-- ============================================================================
-- SIMULASI KONKURENSI K1: DEADLOCK (jalankan di 2 terminal mysql berbeda)
-- ============================================================================
/*
-- [SESI A]                                  -- [SESI B]
USE db_antarrasa;                            USE db_antarrasa;
START TRANSACTION;                           START TRANSACTION;
UPDATE menu SET stok=stok WHERE id_menu=1;   UPDATE menu SET stok=stok WHERE id_menu=2;
-- Tunggu 2 detik, lalu jalankan bersamaan:
UPDATE menu SET stok=stok WHERE id_menu=2;   UPDATE menu SET stok=stok WHERE id_menu=1;
-- Salah satu sesi akan menerima: ERROR 1213 (40001): Deadlock found
-- Solusi: konsistenkan urutan kunci (selalu urut id_menu ASC) dan lakukan retry.
ROLLBACK;                                    ROLLBACK;
*/

-- ============================================================================
-- SIMULASI KONKURENSI K2: DIRTY READ (jalankan di 2 terminal mysql berbeda)
-- ============================================================================
/*
-- [SESI A - penulis tanpa commit]
USE db_antarrasa;
START TRANSACTION;
UPDATE menu SET harga = 99999.00 WHERE id_menu = 1;
-- (JANGAN commit dulu!)

-- [SESI B - pembaca dengan READ UNCOMMITTED vs REPEATABLE READ]
USE db_antarrasa;
SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
SELECT nama_menu, harga FROM menu WHERE id_menu = 1; -- terbaca 99999.00 (dirty read)

SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT nama_menu, harga FROM menu WHERE id_menu = 1; -- tetap 16000.00 (terlindung)

-- [SESI A - batalkan perubahan]
ROLLBACK;
*/
