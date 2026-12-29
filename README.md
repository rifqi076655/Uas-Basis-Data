# AntarRasa — Perancangan dan Implementasi Basis Data Sistem Pemesanan Makanan Daring

> Proyek Ujian Akhir Semester (UAS) Mata Kuliah **Sistem Basis Data (GA07303)**  
> Program Studi S1 Ilmu Komputer, Fakultas Sains dan Kesehatan, Universitas An Nuur  
> Dosen Pengampu: **Rohman Hadi Al Haq, M.Kom**

**Tim Penyusun (Kelompok AntarRasa):**
- **Rifqi Maulana Ilyas** (`2407028`) — Ketua (Analisis Kebutuhan, ERD, Normalisasi, NoSQL & Rencana Terdistribusi)
- **Viliora Melan A** (`2407017`) — Anggota (DDL/DML, Query Kompleks, View/Indeks, SP/Function/Trigger, Transaksi, Keamanan, Backup/Restore, Dokumentasi)

---

## Struktur Berkas

```text
Kelompok_AntarRasa/
├── Laporan_UAS_SBD_AntarRasa_FINAL.docx  # Laporan Bab 1–8, Daftar Pustaka APA, Lampiran A–D
├── db_antarrasa_lengkap.sql              # Gabungan impor 1-langkah (01–04) untuk phpMyAdmin
├── Presentasi_AntarRasa.md               # Alur, naskah bicara 15 menit, demo & Q&A dosen
├── README.md                             # Dokumentasi & artikel teknis ringkas (publikasi)
├── erd/
│   ├── ERD_AntarRasa.png                 # Gambar ERD 12 entitas (Crow's Foot)
│   ├── ERD_AntarRasa.pdf                 # ERD versi PDF
│   └── ERD_AntarRasa.dbml                # File sumber dbdiagram.io
├── sql/
│   ├── 01_schema.sql                     # DDL 12 tabel (PK, FK, UNIQUE, CHECK, DEFAULT)
│   ├── 02_data.sql                       # Data uji fiktif bersih (master ≥ 15 baris, 32 pesanan)
│   ├── 03_views_indexes.sql              # 4 view, 4 indeks komposit, EXPLAIN sebelum/sesudah
│   ├── 04_programmability.sql            # 2 function, 3 stored procedure, 6 trigger
│   ├── 05_queries.sql                    # 14 query kompleks (JOIN, subquery, agregasi)
│   ├── 06_transactions.sql               # Transaksi COMMIT/SAVEPOINT/ROLLBACK & konkurensi
│   └── 07_security.sql                   # 4 user least privilege (GRANT/REVOKE)
└── nosql/
    └── mongodb_demo.js                   # 2 koleksi MongoDB, CRUD + 3 aggregation pipeline
```

## Cara Menjalankan

### 1. MySQL / MariaDB (XAMPP / Laragon)
Jalankan berurutan melalui phpMyAdmin atau terminal:
1. `sql/01_schema.sql`
2. `sql/02_data.sql`
3. `sql/03_views_indexes.sql`
4. `sql/04_programmability.sql`
5. `sql/05_queries.sql` (pembuktian Q1–Q14)
6. `sql/06_transactions.sql` (demo transaksi & konkurensi)
7. `sql/07_security.sql` (membuat 4 akun dengan `GRANT`/`REVOKE`)

Atau impor **1 file** `db_antarrasa_lengkap.sql` untuk memasang skema, data awal, view, indeks, dan objek pemrograman sekaligus. *(Untuk MySQL 8.0 ketat, ubah `DEFAULT CURRENT_DATE` di `01_schema.sql` menjadi `DEFAULT (CURRENT_DATE)`.)*

### 2. MongoDB (`mongosh`)
```bash
mongosh --eval "load('nosql/mongodb_demo.js')"
```

---

## Artikel Blog Teknis: Membangun Basis Data Hibrida "AntarRasa" dengan MySQL dan MongoDB

*Oleh: Rifqi Maulana Ilyas (2407028) & Viliora Melan A (2407017)*

### Mengapa UMKM Kuliner Membutuhkan Basis Data Terstruktur?
Banyak layanan pesan-antar makanan lokal di kota daerah seperti Purwodadi dan Grobogan berawal dari pencatatan sederhana lewat aplikasi pesan instan dan lembar kerja terpisah. Cara ini cepat dimulai, tetapi segera menimbulkan masalah ketika pesanan bertambah: nomor pelanggan dan gerai tercatat berulang, stok menu sering tidak cocok dengan jumlah pesanan, promo terpakai melebihi kuota, dan sulit melacak siapa yang membatalkan transaksi. Untuk menjawab tantangan tersebut, kami merancang **AntarRasa** — fondasi basis data pemesanan makanan daring dengan pendekatan *polyglot persistence* yang menggabungkan keandalan **MySQL/MariaDB (InnoDB)** dan fleksibilitas **MongoDB**.

### Pemodelan 12 Entitas dan Normalisasi hingga 3NF/BCNF
Perancangan dimulai dari 14 kebutuhan informasi dan 12 aturan bisnis. Model konseptual (ERD) memakai notasi Crow’s Foot dengan **12 entitas** yang mewakili seluruh siklus pemesanan: `pelanggan`, `alamat_pelanggan`, `merchant`, `merchant_telepon`, `kategori_menu`, `menu`, `driver`, `promo`, `pesanan`, `detail_pesanan`, `pembayaran`, dan `log_status_pesanan`.

Beberapa keputusan desain penting kami terapkan agar skema benar-benar kuat:
- **Entitas lemah (`alamat_pelanggan`):** satu pelanggan bisa memiliki beberapa alamat kirim (Rumah, Kampus, Kantor) dengan kunci komposit `(id_pelanggan, no_urut_alamat)` dan `ON DELETE CASCADE`. Alamat tujuan pesanan diikat oleh *composite foreign key* agar tidak mungkin memakai alamat milik pelanggan lain.
- **Atribut multivalued (`merchant_telepon`):** karena sebuah gerai dapat memiliki nomor kasir, WhatsApp, sekaligus cabang, nomor telepon dipisahkan menjadi tabel tersendiri.
- **Atribut turunan:** `total_bayar` pada `pesanan` dan `subtotal_item` pada `detail_pesanan` dihitung otomatis sebagai *generated stored column* sehingga nilainya selalu akurat.
- **Relasi beragam:** relasi `1:1` antara `pesanan` dan `pembayaran` dijaga dengan `UNIQUE (id_pesanan)`, relasi `M:N` antara `pesanan` dan `menu` diurai melalui `detail_pesanan` (menyimpan `harga_satuan` historis), serta *self-relationship* pada `driver` mencatat hubungan mentor senior–junior.

Untuk memastikan bebas anomali, dua tabel awal yang belum normal (`pesanan_mentah` dan `katalog_merchant_mentah`) kami uraikan bertahap dari UNF → 1NF (hapus kelompok berulang) → 2NF (hapus ketergantungan parsial) → 3NF/BCNF (hapus ketergantungan transitif).

### Menjaga Integritas Data lewat Constraint, Trigger, dan Transaksi
Di sisi implementasi SQL, kami menerapkan `PRIMARY KEY`, `FOREIGN KEY`, `UNIQUE`, `CHECK`, dan `DEFAULT`. Contohnya, `CHECK (harga > 0)` mencegah harga negatif, `CHECK (jam_tutup > jam_buka)` memastikan jam operasional logis, dan `CHECK (nilai_diskon >= 0 AND nilai_diskon <= subtotal)` mencegah diskon melebihi belanja.

Alur bisnis yang berulang diotomatisasi di dalam basis data melalui **2 function** (`fn_estimasi_ongkir`, `fn_hitung_diskon`), **3 stored procedure** (`sp_buat_pesanan`, `sp_selesaikan_pesanan`, `sp_laporan_pendapatan_merchant`), dan **6 trigger** — mulai dari validasi serta pengurangan stok otomatis, pencatatan audit log perubahan status, pengembalian stok dan kuota promo saat pembatalan, hingga pencegahan *self-mentor* driver baik saat `UPDATE` maupun `INSERT`.

Pada pengujian transaksi dan konkurensi, skenario `COMMIT`, `SAVEPOINT`, dan `ROLLBACK` memastikan sifat ACID bekerja utuh. Simulasi dua sesi paralel membuktikan InnoDB otomatis mendeteksi *deadlock* (`ERROR 1213`) ketika dua transaksi mengunci baris secara berlawanan, dan tingkat isolasi bawaan `REPEATABLE READ` melindungi pembaca dari *dirty read*.

### Optimasi Query, Keamanan Least Privilege, dan Pemulihan
Untuk menjawab 14 kebutuhan informasi, kami menyusun 14 query kompleks (JOIN dalam/luar/self, subquery skalar/IN/EXISTS/berkorelasi, serta agregasi `GROUP BY`/`HAVING`). Selain menyediakan **4 view** siap pakai bagi manajer dan auditor, kami menambahkan **4 indeks komposit** pada kolom filter utama. Pada uji benchmark sintetis 5.000 baris, `EXPLAIN ANALYZE` mencatat perubahan akses dari *full table scan* (`ALL`) ke *range scan*, memangkas baris pemeriksaan 98–99%, dan mempercepat query **9,2×** hingga **25,4×**.

Dari sisi keamanan, kami memisahkan akses menjadi **4 akun** (`admin`, `kasir`, `manajer`, `auditor`) dengan prinsip *least privilege* dan mendemonstrasikan `REVOKE DELETE` pada tabel `log_status_pesanan` agar jejak audit tetap utuh. Pencadangan penuh memakai `mysqldump --routines --triggers --events --single-transaction` telah diuji *restore* ke basis data kosong dengan hasil 100% identik.

### Peran MongoDB dan Arsitektur Terdistribusi
Tidak semua data cocok dipaksa masuk ke tabel relasional. **Pelacakan lokasi GPS driver** ditulis sangat sering dan membutuhkan indeks geospasial `2dsphere` (`$near`) untuk mencari kurir terdekat, sementara **rating dan ulasan pelanggan** bersifat semi-terstruktur (tag cepat, daftar foto, balasan merchant). Kedua data ini ditempatkan di MongoDB dengan operasi CRUD lengkap serta tiga *aggregation pipeline* (rata-rata rating per merchant, tag terpopuler, dan rata-rata kecepatan berdasarkan status pengantaran).

Saat skala layanan berkembang, kami merancang topologi replikasi **Primary–Replica** pada MySQL dan **Replica Set 3 node** pada MongoDB, ditambah *sharding* horizontal data GPS berbasis `{ kode_wilayah, id_driver, bucket_tanggal }`. Mengacu pada teorema **CAP**, Domain Transaksi Inti (MySQL) mengutamakan konsistensi kuat (**CP**), sedangkan Domain Telemetri dan Ulasan (MongoDB) mengutamakan ketersediaan dan latensi rendah (**AP**).

### Tantangan Teknis dan Pembelajaran Utama
Selama proses pengerjaan, kami menemukan beberapa masalah nyata yang sangat berguna sebagai pembelajaran rekayasa basis data. Pertama, saat mengekspor basis data dari phpMyAdmin pada MariaDB 10.4, klausa `CHECK` constraint dan atribut tabel sempat terpotong dari berkas hasil dump. Masalah ini kami selesaikan dengan memisahkan berkas skema (`01_schema.sql`) secara bersih dan memverifikasi ulang seluruh 27 constraint `CHECK` serta relasi kunci asing. Kedua, pengujian indeks `EXPLAIN` pada dataset awal 32 baris tidak menunjukkan perbedaan mencolok, sehingga kami menambahkan tabel uji sintetis 5.000 baris agar efek perubahan `ALL` ke `range scan` dapat diukur secara objektif. Ketiga, kami melengkapi trigger validasi *self-mentor* driver agar aktif baik pada `UPDATE` maupun `INSERT`.

### Penutup
Kombinasi MySQL/MariaDB dan MongoDB memberi AntarRasa fondasi data yang konsisten, aman, terukur, dan siap dikembangkan ke skala aplikasi nyata. Seluruh skrip SQL, diagram ERD, skrip MongoDB, serta laporan lengkap telah dikemas dalam repositori ini menggunakan data fiktif. Penggunaan alat bantu AI dalam proses audit dan penyusunan dokumentasi dideklarasikan secara terbuka pada Lampiran D laporan.
