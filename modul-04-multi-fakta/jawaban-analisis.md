# Jawaban Pertanyaan Analisis

## 1. Seorang rekan mengusulkan menggabungkan penjualan dan persediaan menjadi satu tabel fakta agar tidak perlu drill-across. Jelaskan mengapa usulan ini keliru, dengan menunjuk pada grain kedua proses.
Kedua proses punya grain yang berbeda, dan satu tabel fakta hanya boleh punya satu grain.

	Penjualan	Persediaan
Jenis	Transaction fact	Periodic snapshot
Grain	Satu baris per produk per baris struk	Satu baris per produk per toko per hari
Baris tercipta	Hanya bila ada kejadian (sparse)	Setiap periode, meski tidak ada kejadian (dense)
Dimensi	Produk, toko, tanggal, waktu, pelanggan, kasir, nomor struk	Produk, toko, tanggal
Measure	unit_terjual: aditif di semua dimensi	Saldo: semi-aditif, tidak boleh dijumlahkan lintas waktu

Jika keduanya digabung, hanya ada dua kemungkinan, dan keduanya merusak:

Grain mengikuti penjualan. Saldo stok harus diulang pada setiap baris transaksi. Produk dengan lima transaksi dalam sehari menghitung saldonya lima kali, sehingga SUM(saldo) membengkak. Produk yang tidak terjual sama sekali tidak punya baris, jadi stoknya tidak tercatat, padahal produk itulah yang paling perlu diawasi.
Grain mengikuti snapshot. Tabel menjadi sebesar kombinasi produk × toko × hari, yaitu skala belasan miliar baris seperti hitungan kita di awal. Penjualan harus diringkas per hari, sehingga nomor struk, waktu, pelanggan, dan kasir hilang. Sebagian besar baris juga berisi unit_terjual kosong atau nol.

Drill-across tidak perlu dihindari. Ia memang cara yang benar: setiap fakta diagregasi pada grain aslinya, hingga setingkat dimensi yang dipakai bersama (conformed dimension: produk, toko, periode). Hasil kedua agregat itu baru digabungkan. Dengan begitu, aturan penjumlahan setiap measure tetap terjaga.

## 2. Pada query drill-across Anda, sebagian baris memiliki rata_saldo tetapi unit_terjual-nya NULL. Apa arti bisnisnya, dan mengapa baris ini justru lebih menarik daripada baris yang lengkap?

Asumsi saya, query drill-across Anda menggabungkan dua hasil agregat dengan FULL OUTER JOIN.

Arti bisnisnya: produk itu punya stok pada periode tersebut, tetapi tidak ada satu pun penjualan. Ini adalah stok yang mengendap (dead atau slow-moving stock). Di tabel penjualan yang sparse, ketiadaan baris berarti tidak ada transaksi. Untuk perhitungan perputaran stok (unit_terjual / rata_saldo), NULL ini diperlakukan sebagai 0 di lapisan penyajian dengan COALESCE.

Mengapa lebih menarik daripada baris lengkap:

Baris lengkap hanya mengonfirmasi bahwa produk yang disimpan memang laku. Itu kondisi normal dan tidak menuntut tindakan.
Baris tanpa penjualan menunjukkan modal yang tertahan di gudang, risiko kedaluwarsa atau usang, dan ruang rak yang terpakai. Dari sini lahir keputusan: diskon, retur ke pemasok, atau menghentikan pemesanan ulang.
Baris ini hanya muncul karena memakai FULL OUTER JOIN. INNER JOIN akan membuangnya, dan itu justru membuang temuan terpentingnya.

Kasus kebalikannya, unit_terjual ada tetapi rata_saldo NULL, juga patut diperiksa. Penyebabnya bisa stok habis, penjualan tanpa pencatatan stok, atau snapshot yang gagal dimuat.

Sebelum menyimpulkan stok mengendap, pastikan penjualan periode itu sudah selesai dimuat. Baris NULL bisa juga berasal dari celah pemuatan.


## 3.Factless fact cakupan promosi Anda memuat ratusan ribu baris tanpa satu pun measure. Seorang rekan menyebutnya pemborosan ruang. Bantah dengan satu pertanyaan bisnis yang hanya dapat dijawab olehnya.

Satu pertanyaan yang hanya dapat dijawab olehnya:

> Produk apa saja yang sedang dipromosikan di suatu toko pada suatu tanggal tetapi tidak terjual satu pun?

Tabel penjualan hanya mencatat apa yang terjadi. Produk yang dipromosikan namun tidak laku tidak meninggalkan baris di sana, sehingga ketiadaannya tidak bisa ditemukan dari tabel itu. Atribut promosi pada baris penjualan hanya menunjukkan promosi yang menghasilkan penjualan. Tabel cakupan memberi daftar yang seharusnya ada, sehingga kekurangan bisa dideteksi:

```sql
SELECT c.produk_key, c.toko_key, c.tanggal_key
FROM   fakta_cakupan_promosi c
LEFT JOIN fakta_penjualan s
       ON s.produk_key  = c.produk_key
      AND s.toko_key    = c.toko_key
      AND s.tanggal_key = c.tanggal_key
WHERE  c.promosi_key = :promosi
  AND  s.produk_key IS NULL;      -- dipromosikan, tetapi tidak terjual
```
Daftar ini juga menjadi penyebut untuk menilai efektivitas promosi, misalnya persentase kombinasi produk-toko-hari berpromosi yang menghasilkan penjualan.

“Tanpa measure” tidak berarti tanpa isi. Faktanya adalah keberadaan baris itu sendiri, dan ukurannya didapat dari COUNT(*). Baris tabel ini hanya berisi beberapa kunci integer, jadi ratusan ribu baris berukuran puluhan megabita. Itu jauh lebih murah daripada pertanyaan bisnis yang tidak bisa dijawab tanpanya.

