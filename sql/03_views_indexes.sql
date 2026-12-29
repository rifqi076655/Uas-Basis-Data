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
EXPLAIN SELECT id_pesanan, kode_pesanan, total_bayar
FROM pesanan
WHERE status_pesanan = 'SELESAI'
  AND waktu_pesan BETWEEN '2026-11-01 00:00:00' AND '2026-11-30 23:59:59';

EXPLAIN SELECT id_pesanan, kode_pesanan, total_bayar
FROM pesanan
WHERE id_merchant = 7
  AND waktu_pesan BETWEEN '2026-09-01 00:00:00' AND '2026-12-31 23:59:59';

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
EXPLAIN SELECT id_pesanan, kode_pesanan, total_bayar
FROM pesanan
WHERE status_pesanan = 'SELESAI'
  AND waktu_pesan BETWEEN '2026-11-01 00:00:00' AND '2026-11-30 23:59:59';

EXPLAIN SELECT id_pesanan, kode_pesanan, total_bayar
FROM pesanan
WHERE id_merchant = 7
  AND waktu_pesan BETWEEN '2026-09-01 00:00:00' AND '2026-12-31 23:59:59';
