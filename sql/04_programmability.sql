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
