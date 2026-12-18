# Laporan Praktikum Modul 9 - Latihan 9.1

## Identitas
- Nama: Naufal Aziz Ferdian
- NIM: 124450116
- Kelas: RC
- Tanggal: 23 November 2026

## Tujuan
Menguji apakah tafsiran atas tren penjualan per kategori pada tingkat nasional tetap berlaku ketika di-slice (difilter) ke tingkat provinsi, serta menjelaskan mengapa angka agregat nasional dapat menyembunyikan pola lokal.

## Lingkungan Praktikum
- DBMS: PostgreSQL 17
- Perkakas: Jupyter Notebook (Workbench), pustaka pandas dan matplotlib
- Data: `ds-penjualan-bulanan.csv` (agregasi dari `mart.v_penjualan_bulanan`, memuat tahun 2024 dan 2025; laporan ini memakai 2024)

## Langkah dan Hasil

### 1. Tafsiran Grafik Nasional
Saya menjalankan `dashboard.bangun(periode=(202401, 202412))` untuk melihat tren seluruh Indonesia. Grafik menunjukkan kategori Makanan unggul jelas dengan total nilai sekitar Rp4,70 miliar (sekitar 29% dari total nasional, selisih sekitar Rp1,5 miliar dari peringkat kedua). Tiga kategori di bawahnya saling berdekatan, yaitu Rumah Tangga (Rp3,22 M), Minuman (Rp3,20 M), dan Perawatan Diri (Rp3,16 M), sedangkan Elektronik (Rp1,67 M) jauh lebih rendah.

### 2. Filter Provinsi Lampung (Provinsi Berukuran Rata-Rata)
Saya menjalankan `dashboard.bangun(periode=(202401, 202412), provinsi="Lampung")`. Total penjualan setahun di Lampung adalah Rp2.267.609.912,80. Angka ini menyumbang sekitar 14,2% dari total nasional (Rp16.008.162.127,71), yang berarti hampir persis 1/7 bagian. Dengan demikian, Lampung bukanlah "provinsi kecil", melainkan provinsi berukuran rata-rata (peringkat 4 dari 7 provinsi).

Urutan kategori di Lampung berubah: Makanan tetap nomor satu, tetapi **Perawatan Diri (Rp453.879.241,53) naik ke peringkat 3**, menggeser Minuman (Rp439.505.284,67) ke peringkat 4.

### 3. Filter Provinsi DKI Jakarta (Provinsi Terbesar)
Sebagai pembanding, saya menjalankan `dashboard.bangun(periode=(202401, 202412), provinsi="DKI Jakarta")`. DKI Jakarta adalah provinsi dengan pangsa terbesar, yaitu 16,1% (Rp2.571.073.027,98), tetapi angka ini tetap bukan mayoritas dari total nasional.

Urutan kategori di DKI Jakarta: Makanan (1), **Perawatan Diri (2)**, Rumah Tangga (3), Minuman (4), dan Elektronik (5). Bentuk grafik DKI Jakarta **tidak menyerupai** grafik nasional. Pergeseran urutan di DKI justru lebih tajam, karena Perawatan Diri naik dua peringkat dari posisi nasional.

## Analisis

### Mengapa Tafsiran Nasional Tidak Sepenuhnya Berlaku?
Agregat nasional pada dasarnya adalah campuran dari tujuh provinsi dengan pangsa yang hampir setara (berkisar antara 13,0% hingga 16,1%). Tidak ada satu provinsi pun yang cukup besar untuk menyeret bentuk grafik nasional. Karena sebaran yang sangat rata ini, slice (filter) ke tingkat provinsi, baik provinsi berukuran rata-rata seperti Lampung maupun provinsi terbesar seperti DKI, dapat mengubah urutan kategori. Pergeseran yang konsisten terjadi di kedua provinsi adalah naiknya Perawatan Diri dan turunnya Minuman.

Perlu dicatat bahwa persentase kategori di tingkat provinsi lebih aman dihitung terhadap total provinsi itu sendiri, bukan terhadap total nasional.

### Keterbatasan Grafik dan Klaim "Pola Berlawanan Arah"
Meskipun urutan berubah, besaran pergeserannya tergolong tipis. Di Lampung, selisih antara Perawatan Diri dan Minuman hanya sekitar Rp14,4 juta (3,2%). Oleh karena itu, klaim bahwa terdapat "pola lokal yang berlawanan arah" adalah berlebihan. Yang dapat disimpulkan dengan aman adalah adanya pergeseran urutan tipis yang konsisten. Untuk membuktikan adanya preferensi lokal yang signifikan, diperlukan dataset dengan grain (butir) yang lebih halus, seperti mingguan atau harian, karena data saat ini hanya berbutir bulan.

### Catatan Ketelitian Data
Saat memverifikasi angka, ditemukan bahwa query pangsa provinsi yang dijalankan sebelumnya menghasilkan total Rp15.958.162.127,71, sedangkan total dari tabel fakta adalah Rp16.008.162.127,71 (selisih Rp50.000.000). Total Rp16.008.162.127,71 diverifikasi dari empat sumber yang hasilnya identik: tabel fakta tanpa join, tabel fakta dengan join `dim_toko`, `mart.v_penjualan_bulanan`, dan berkas `ds-penjualan-bulanan.csv` yang dipakai dashboard (setelah difilter tahun 2024). Total per provinsi juga berjumlah tepat Rp16.008.162.127,71, dan selisih fakta terhadap mart bernilai 0 untuk setiap provinsi dan kategori. Seluruh persentase pangsa di laporan ini dihitung terhadap total tersebut.

Selisih Rp50 juta tidak dapat direproduksi dari fakta, mart, CSV, maupun total provinsi. Pencarian transaksi bernilai tepat Rp50 juta tidak menghasilkan baris, dan tidak ada kelompok `flag_key` dan `sumber_asal` yang totalnya Rp50 juta. Karena selisihnya berupa angka bulat sementara total fakta memiliki pecahan sen, selisih ini diduga berasal dari kesalahan pencatatan atau filter tambahan pada query lama, bukan dari baris data yang hilang.

Verifikasi per kategori menemukan temuan terpisah. Jumlah lima kategori utama pada Langkah 1 adalah Rp15.940.356.653,68, lebih kecil daripada total nasional. Sisanya terdiri atas baris berkategori `NULL` (tampil sebagai "(tanpa kategori)" di CSV) senilai Rp67.480.867,49 (sekitar 0,42% dari total) dan kategori "Makanan dan Minuman" senilai Rp324.606,54 yang tampak sebagai label tidak baku. Keduanya konsisten antara fakta, mart, dan CSV. Nilainya kecil sehingga tidak mengubah urutan kategori, tetapi kategori `NULL` dan label tidak baku tersebut perlu dibersihkan pada dimensi produk.

## Kesimpulan
Tafsiran nasional tidak berlaku penuh di tingkat provinsi: urutan kategori berubah ketika di-slice, dengan Perawatan Diri naik dan Minuman turun, baik di Lampung maupun DKI Jakarta. Namun, karena pangsa antarprovinsi hampir setara dan selisih antarkategori tipis, pergeseran ini belum cukup kuat untuk disebut sebagai pola lokal yang berlawanan arah. Analisis tingkat provinsi tetap penting untuk pengambilan keputusan regional, tetapi kesimpulan tentang preferensi lokal memerlukan data berbutir lebih halus.

## Lampiran

### Grafik Nasional
![Dashboard Nasional](gambar/dashboard.png)

### Grafik Provinsi Lampung
![Dashboard Lampung](gambar/dashboard-lampung-2024.png)

### Grafik Provinsi DKI Jakarta
![Dashboard DKI Jakarta](gambar/dashboard-dki-2024.png)
