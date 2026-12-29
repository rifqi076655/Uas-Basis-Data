-- ============================================================================
-- 05_queries.sql — 14 Query Kompleks (KI-01 s.d. KI-14)
-- Mencakup: 4 JOIN (INNER, LEFT, RIGHT, SELF), 4 SUBQUERY (Skalar, IN,
--           EXISTS/NOT EXISTS, Correlated), 6 AGREGASI (GROUP BY, HAVING, CASE)
-- Database: db_antarrasa (AntarRasa)
-- ============================================================================

USE db_antarrasa;

-- Q1 (KI-01): INNER JOIN — Riwayat lengkap 15 pesanan selesai terbaru
SELECT
  p.kode_pesanan,
  pl.nama_lengkap AS pelanggan,
  m.nama_merchant AS merchant,
  d.nama_driver AS driver,
  p.subtotal,
  p.nilai_diskon,
  p.ongkos_kirim,
  p.total_bayar,
  pb.metode_bayar,
  pb.status_bayar
FROM pesanan p
INNER JOIN pelanggan pl ON pl.id_pelanggan = p.id_pelanggan
INNER JOIN merchant m ON m.id_merchant = p.id_merchant
INNER JOIN driver d ON d.id_driver = p.id_driver
INNER JOIN pembayaran pb ON pb.id_pesanan = p.id_pesanan
WHERE p.status_pesanan = 'SELESAI'
ORDER BY p.waktu_pesan DESC
LIMIT 15;

-- Q2 (KI-02): LEFT OUTER JOIN — Seluruh menu beserta total terjual (termasuk yang 0)
SELECT
  mn.id_menu,
  m.nama_merchant,
  mn.nama_menu,
  mn.harga,
  COALESCE(SUM(dp.jumlah), 0) AS total_terjual,
  CASE WHEN COALESCE(SUM(dp.jumlah), 0) = 0 THEN 'BELUM TERJUAL' ELSE 'TERJUAL' END AS status_jual
FROM menu mn
INNER JOIN merchant m ON m.id_merchant = mn.id_merchant
LEFT OUTER JOIN detail_pesanan dp ON dp.id_menu = mn.id_menu
GROUP BY mn.id_menu, m.nama_merchant, mn.nama_menu, mn.harga
ORDER BY total_terjual ASC, mn.id_menu ASC;

-- Q3 (KI-03): RIGHT OUTER JOIN — Rekap seluruh promo (termasuk yang belum terpakai)
SELECT
  pr.kode_promo,
  pr.nama_promo,
  pr.status_promo,
  pr.kuota,
  COUNT(p.id_pesanan) AS kali_dipakai,
  COALESCE(SUM(p.nilai_diskon), 0) AS total_potongan_diberikan
FROM pesanan p
RIGHT OUTER JOIN promo pr ON pr.id_promo = p.id_promo
GROUP BY pr.id_promo, pr.kode_promo, pr.nama_promo, pr.status_promo, pr.kuota
ORDER BY kali_dipakai DESC, pr.kode_promo ASC;

-- Q4 (KI-04): SELF JOIN — Hierarki driver junior dan mentor senior + total antar selesai
SELECT
  jr.id_driver,
  jr.nama_driver AS nama_driver,
  COALESCE(sr.nama_driver, 'Mentor Senior (Utama)') AS mentor,
  jr.jenis_kendaraan,
  jr.rating_rata,
  COUNT(CASE WHEN p.status_pesanan = 'SELESAI' THEN 1 END) AS pengantaran_selesai
FROM driver jr
LEFT JOIN driver sr ON sr.id_driver = jr.id_driver_mentor
LEFT JOIN pesanan p ON p.id_driver = jr.id_driver
GROUP BY jr.id_driver, jr.nama_driver, sr.nama_driver, jr.jenis_kendaraan, jr.rating_rata
ORDER BY sr.nama_driver IS NOT NULL, sr.nama_driver, jr.id_driver;

-- Q5 (KI-05): SUBQUERY SKALAR — Menu dengan harga di atas rata-rata seluruh katalog
SELECT
  mn.id_menu,
  m.nama_merchant,
  mn.nama_menu,
  mn.harga,
  (SELECT ROUND(AVG(harga), 2) FROM menu) AS rata_harga_global
FROM menu mn
JOIN merchant m ON m.id_merchant = mn.id_merchant
WHERE mn.harga > (SELECT AVG(harga) FROM menu)
ORDER BY mn.harga DESC;

-- Q6 (KI-06): SUBQUERY IN — Pelanggan yang pernah membeli Makanan Pedas / Kuliner Tradisional
SELECT
  pl.id_pelanggan,
  pl.nama_lengkap,
  pl.email,
  pl.tgl_daftar
FROM pelanggan pl
WHERE pl.id_pelanggan IN (
  SELECT DISTINCT p.id_pelanggan
  FROM pesanan p
  JOIN detail_pesanan dp ON dp.id_pesanan = p.id_pesanan
  JOIN menu mn ON mn.id_menu = dp.id_menu
  JOIN kategori_menu k ON k.id_kategori = mn.id_kategori
  WHERE k.nama_kategori IN ('Makanan Pedas', 'Kuliner Tradisional')
    AND p.status_pesanan = 'SELESAI'
)
ORDER BY pl.id_pelanggan;

-- Q7 (KI-07): SUBQUERY EXISTS / NOT EXISTS — Merchant BUKA yang sukses tanpa batal
SELECT
  m.id_merchant,
  m.nama_merchant,
  m.kecamatan,
  m.rating_rata
FROM merchant m
WHERE m.status_buka = 'BUKA'
  AND EXISTS (
    SELECT 1 FROM pesanan p1
    WHERE p1.id_merchant = m.id_merchant
      AND p1.status_pesanan = 'SELESAI'
  )
  AND NOT EXISTS (
    SELECT 1 FROM pesanan p2
    WHERE p2.id_merchant = m.id_merchant
      AND p2.status_pesanan = 'DIBATALKAN'
  )
ORDER BY m.rating_rata DESC;

-- Q8 (KI-08): SUBQUERY BERKORELASI — Menu termahal di masing-masing merchant
SELECT
  m.nama_merchant,
  mn.nama_menu,
  mn.harga
FROM menu mn
JOIN merchant m ON m.id_merchant = mn.id_merchant
WHERE mn.harga = (
  SELECT MAX(mn2.harga)
  FROM menu mn2
  WHERE mn2.id_merchant = mn.id_merchant
)
ORDER BY mn.harga DESC, m.nama_merchant ASC;

-- Q9 (KI-09): AGREGASI GROUP BY + HAVING — Omzet bersih merchant (>= 2 pesanan selesai)
SELECT
  m.id_merchant,
  m.nama_merchant,
  COUNT(p.id_pesanan) AS jumlah_pesanan,
  SUM(p.subtotal) AS penjualan_kotor,
  SUM(p.nilai_diskon) AS total_diskon,
  SUM(p.subtotal - p.nilai_diskon) AS omzet_bersih,
  ROUND(AVG(p.subtotal - p.nilai_diskon), 2) AS rata_nilai_pesanan
FROM merchant m
JOIN pesanan p ON p.id_merchant = m.id_merchant
WHERE p.status_pesanan = 'SELESAI'
GROUP BY m.id_merchant, m.nama_merchant
HAVING COUNT(p.id_pesanan) >= 2
ORDER BY omzet_bersih DESC;

-- Q10 (KI-10): AGREGASI GROUP BY + HAVING — Pelanggan loyal (belanja >= Rp100.000)
SELECT
  pl.id_pelanggan,
  pl.nama_lengkap,
  COUNT(p.id_pesanan) AS frekuensi_order,
  SUM(p.total_bayar) AS total_belanja,
  MAX(p.waktu_pesan) AS pesanan_terakhir
FROM pelanggan pl
JOIN pesanan p ON p.id_pelanggan = pl.id_pelanggan
WHERE p.status_pesanan = 'SELESAI'
GROUP BY pl.id_pelanggan, pl.nama_lengkap
HAVING SUM(p.total_bayar) >= 100000
ORDER BY total_belanja DESC;

-- Q11 (KI-11): AGREGASI GROUP BY + HAVING — Driver cepat (<= 40 menit, >= 2 antar)
SELECT
  d.id_driver,
  d.nama_driver,
  COUNT(p.id_pesanan) AS total_antar,
  ROUND(AVG(TIMESTAMPDIFF(MINUTE, p.waktu_pesan, p.waktu_selesai)), 2) AS rata_menit_antar,
  SUM(p.ongkos_kirim) AS total_ongkir
FROM driver d
JOIN pesanan p ON p.id_driver = d.id_driver
WHERE p.status_pesanan = 'SELESAI'
GROUP BY d.id_driver, d.nama_driver
HAVING COUNT(p.id_pesanan) >= 2
   AND AVG(TIMESTAMPDIFF(MINUTE, p.waktu_pesan, p.waktu_selesai)) <= 40
ORDER BY rata_menit_antar ASC;

-- Q12 (KI-12): AGREGASI GROUP BY + HAVING — Rasio keberhasilan pesanan per bulan (>= 4 pesanan)
SELECT
  DATE_FORMAT(p.waktu_pesan, '%Y-%m') AS periode_bulan,
  COUNT(*) AS total_pesanan,
  SUM(CASE WHEN p.status_pesanan = 'SELESAI' THEN 1 ELSE 0 END) AS pesanan_selesai,
  SUM(CASE WHEN p.status_pesanan = 'DIBATALKAN' THEN 1 ELSE 0 END) AS pesanan_batal,
  ROUND(SUM(CASE WHEN p.status_pesanan = 'SELESAI' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2) AS rasio_sukses_persen,
  SUM(CASE WHEN p.status_pesanan = 'SELESAI' THEN p.total_bayar ELSE 0 END) AS total_nilai_transaksi
FROM pesanan p
GROUP BY DATE_FORMAT(p.waktu_pesan, '%Y-%m')
HAVING COUNT(*) >= 4
ORDER BY periode_bulan ASC;

-- Q13 (KI-13): JOIN + AGREGASI — Distribusi pesanan & nilai transaksi per kecamatan tujuan
SELECT
  ap.kecamatan,
  COUNT(p.id_pesanan) AS jumlah_pesanan,
  SUM(CASE WHEN p.status_pesanan = 'SELESAI' THEN p.total_bayar ELSE 0 END) AS total_transaksi
FROM pesanan p
JOIN alamat_pelanggan ap
  ON ap.id_pelanggan = p.id_pelanggan
 AND ap.no_urut_alamat = p.no_urut_alamat
GROUP BY ap.kecamatan
ORDER BY jumlah_pesanan DESC;

-- Q14 (KI-14): AGREGASI + CASE — Popularitas metode pembayaran & status
SELECT
  pb.metode_bayar,
  COUNT(*) AS total_trx,
  SUM(CASE WHEN pb.status_bayar = 'LUNAS' THEN 1 ELSE 0 END) AS trx_lunas,
  SUM(CASE WHEN pb.status_bayar = 'REFUND' THEN 1 ELSE 0 END) AS trx_refund,
  SUM(CASE WHEN pb.status_bayar = 'BELUM_BAYAR' THEN 1 ELSE 0 END) AS trx_belum_bayar,
  SUM(CASE WHEN pb.status_bayar = 'LUNAS' THEN pb.jumlah_bayar ELSE 0 END) AS nilai_lunas
FROM pembayaran pb
GROUP BY pb.metode_bayar
ORDER BY total_trx DESC;
