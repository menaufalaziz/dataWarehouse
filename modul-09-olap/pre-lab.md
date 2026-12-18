# Pre-lab Modul 09

| Komponen | Isi |
|---|---|
| Nama | Dimas Arya Ramadhan |
| NIM | 124450118 |
| Kelas | RC |
| Tanggal | 23 November 2026 |

## Jawaban Pertanyaan Pre-lab

**a. Sebuah laporan menampilkan penjualan per kategori, lalu satu baris “Total”. Bagaimana query membedakan baris total itu dari baris kategori yang namanya kebetulan kosong?**

Query harus menggunakan fungsi `GROUPING()`. Fungsi ini mengembalikan nilai `1` jika sebuah baris adalah hasil ringkasan (subtotal/total) dan `0` jika itu data asli. Dengan `CASE WHEN GROUPING(kategori) = 1 THEN 'TOTAL' ELSE COALESCE(kategori, 'Tanpa Kategori') END`, kita bisa memberi label "TOTAL" untuk baris ringkasan, tanpa tertukar dengan baris kategori yang memang kosong (`NULL`) di data aslinya.

**b. Anda ingin menampilkan pangsa setiap kategori terhadap total nasional, tetapi tetap menampilkan rincian per produk. Mengapa GROUP BY saja tidak cukup?**

Karena `GROUP BY` akan meringkas (mengelompokkan) baris-baris per produk menjadi satu baris per kategori, sehingga rincian produknya hilang. Untuk menampilkan pangsa sekaligus mempertahankan rincian per produk, kita harus menggunakan **Window Function**, misalnya `SUM(nilai) OVER (PARTITION BY kategori)`. Window function menghitung total kategori tanpa menghilangkan baris-baris produk aslinya.

**c. Dari empat pertanyaan Modul 1, mana yang menurut Anda paling sulit dijawab dengan gudang data yang sekarang? Mengapa?**

Pertanyaan nomor 4 (Pada jam berapa dan di tipe toko mana nilai penjualan per struk tertinggi, dan apakah polanya berbeda antara akhir pekan dan hari kerja?). Ini paling sulit karena data pada gudang data saat ini (dataset dashboard) sudah diagregasi per bulan. Untuk menjawabnya, kita membutuhkan data dengan grain yang sangat halus (per transaksi/per jam) dan dimensi waktu yang memiliki atribut jam serta penanda akhir pekan, yang belum tersedia di dataset mart saat ini. 