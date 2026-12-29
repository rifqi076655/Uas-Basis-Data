// ============================================================================
// mongodb_demo.js — Demo NoSQL MongoDB AntarRasa (data fiktif)
// Jalankan di mongosh:
//   load("path/ke/folder/nosql/mongodb_demo.js")
//   Contoh Windows: load("C:/Users/user/Desktop/Semester 5/sistem basis data/Uas/uas fiks/nosql/mongodb_demo.js")
// Database: antarrasa_nosql | Koleksi: pelacakan_lokasi_driver, rating_ulasan
// ============================================================================

db = db.getSiblingDB("antarrasa_nosql");
const lacak = db.pelacakan_lokasi_driver;
const ulasan = db.rating_ulasan;

function tampil(judul, hasil) {
  print("\n=== " + judul + " ===");
  printjson(hasil);
}

// Kosongkan dua koleksi demo agar skrip bisa dijalankan berulang tanpa duplikasi
lacak.drop();
ulasan.drop();
lacak.createIndex({ lokasi: "2dsphere" });

// 1. CREATE
function titik(idPesanan, kode, idDriver, nama, status, lng, lat, kecepatan) {
  return {
    id_pesanan: idPesanan,
    kode_pesanan: kode,
    id_driver: idDriver,
    nama_driver: nama,
    status_pengantaran: status,
    lokasi: { type: "Point", coordinates: [lng, lat] },
    kecepatan_kmh: kecepatan,
    info_perangkat: { baterai_persen: 74, jaringan: "4G", akurasi_gps_m: 4.5 },
    timestamp: new Date()
  };
}

tampil("CREATE lokasi driver", lacak.insertMany([
  titik(31, "AR-202612-031", 3, "Slamet Riyadi", "DIANTAR", 110.9165, -7.0869, 28.4),
  titik(29, "AR-202612-029", 10, "Yusuf Maulana", "SELESAI", 110.9180, -7.0880, 0),
  titik(28, "AR-202612-028", 1, "Agus Supriyanto", "SELESAI", 110.9500, -7.1200, 0)
]));

function rating(idPesanan, idMerchant, nama, rm, rd, komentar, tag, foto) {
  return {
    id_pesanan: idPesanan,
    id_merchant: idMerchant,
    nama_merchant: nama,
    rating_merchant: rm,
    rating_driver: rd,
    komentar: komentar,
    tag_cepat: tag,
    foto_ulasan: foto
  };
}

tampil("CREATE ulasan", ulasan.insertMany([
  rating(1, 1, "Warung Soto Bu Sri", 5, 5, "Kuah soto masih hangat.", ["Hangat", "Porsi Pas"],
         ["https://cdn.antarrasa.example/ulasan/p1_soto.jpg"]),
  rating(2, 2, "Ayam Geprek Nusantara", 5, 4, "Sambalnya mantap.", ["Pedas"], []),
  rating(11, 2, "Ayam Geprek Nusantara", 4, 5, "Enak, agak lama sedikit.", ["Enak"], []),
  rating(7, 7, "Sate Kambing Mbah Jo", 5, 5, "Satenya empuk.", ["Empuk"],
         ["https://cdn.antarrasa.example/ulasan/p7_sate.jpg"]),
  rating(19, 7, "Sate Kambing Mbah Jo", 5, 4, "Bumbunya pas.", ["Rekomendasi"], [])
]));

// 2. READ
tampil("READ ulasan bintang 5", ulasan.find(
  { rating_merchant: 5 },
  { _id: 0, nama_merchant: 1, komentar: 1 }
).toArray());

tampil("READ driver dalam radius 2 km", lacak.find({
  lokasi: {
    $near: {
      $geometry: { type: "Point", coordinates: [110.9168, -7.0868] },
      $maxDistance: 2000
    }
  }
}, { _id: 0, nama_driver: 1, lokasi: 1 }).toArray());

// 3. UPDATE
tampil("UPDATE balasan merchant", ulasan.updateOne(
  { id_pesanan: 2 },
  {
    $set: { balasan_merchant: { pesan: "Terima kasih kak!", waktu: new Date() } },
    $push: { tag_cepat: "Merchant Responsif" }
  }
));
tampil("Hasil setelah update", ulasan.findOne({ id_pesanan: 2 }, { _id: 0 }));

// 4. DELETE (buat dokumen uji dulu agar terlihat hasil penghapusannya)
ulasan.insertOne({ id_pesanan: 999, komentar: "data uji hapus" });
tampil("DELETE data uji", ulasan.deleteOne({ id_pesanan: 999 }));

// 5. AGGREGATION
tampil("AGG 1: rata-rata rating per merchant", ulasan.aggregate([
  {
    $group: {
      _id: "$nama_merchant",
      jumlah_ulasan: { $sum: 1 },
      rata_merchant: { $avg: "$rating_merchant" },
      rata_driver: { $avg: "$rating_driver" },
      ulasan_berfoto: { $sum: { $cond: [{ $gt: [{ $size: "$foto_ulasan" }, 0] }, 1, 0] } }
    }
  },
  { $sort: { rata_merchant: -1, jumlah_ulasan: -1 } }
]).toArray());

tampil("AGG 2: tag paling sering", ulasan.aggregate([
  { $unwind: "$tag_cepat" },
  { $group: { _id: "$tag_cepat", total: { $sum: 1 } } },
  { $sort: { total: -1, _id: 1 } }
]).toArray());

tampil("AGG 3: kecepatan per status antar", lacak.aggregate([
  {
    $group: {
      _id: "$status_pengantaran",
      jumlah_titik: { $sum: 1 },
      rata_kecepatan: { $avg: "$kecepatan_kmh" }
    }
  }
]).toArray());
