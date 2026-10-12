# Jawaban anlisis
>by: Naufal Azid Ferdian(124450116)

## 1. Anda memuat fakta_penjualan dengan INNER JOIN ke dim_produk. Sebulan kemudian, sumber menambahkan produk baru yang belum masuk dimensi. Apa yang terjadi pada pemuatan berikutnya, dan mengapa kesalahan semacam ini sulit terdeteksi?

Baris fakta untuk produk baru itu hilang tanpa pesan apa pun. INNER JOIN hanya mempertahankan baris yang punya pasangan, jadi transaksi dengan produk yang belum ada di dimensi tidak masuk ke fakta_penjualan. Pemuatan tetap selesai tanpa galat, dan tidak ada peringatan.

Kesalahan ini sulit terdeteksi karena:

Hasilnya tampak normal. Query tetap berjalan, dan angkanya masuk akal.
Yang berkurang hanya sebagian kecil baris, sehingga total terlihat wajar.
Tidak ada tanda di tabel fakta bahwa sesuatu hilang, karena baris yang hilang memang tidak ada di sana.
Hanya pembandingan dengan sumber (rekonsiliasi jumlah baris dan total) yang bisa mengungkapkannya.

Pencegahannya: muat dimensi sebelum fakta, gunakan LEFT JOIN dengan COALESCE ke anggota dimensi “tidak diketahui” (misalnya produk_key = -1), dan jalankan rekonsiliasi setiap pemuatan. Dengan begitu penjualan produk baru tetap tercatat dan masalahnya terlihat sebagai baris “tidak diketahui”, bukan menghilang.

## 2. Seorang rekan mengusulkan menyimpan kolom margin_persen pada fakta_penjualan agar tidak perlu dihitung berulang. Jelaskan mengapa usulan ini keliru, dan sebutkan apa yang seharusnya disimpan sebagai gantinya.

Margin persen adalah rasio, dan rasio tidak aditif. Jumlah atau rata-rata sederhana dari persentase per baris menghasilkan angka yang salah. Contoh: baris A dengan penjualan 1.000 dan margin 50%, baris B dengan penjualan 100 dan margin 10%. Rata-rata sederhananya 30%, padahal margin gabungan sebenarnya (500 + 10) / 1.100 ≈ 46%. Baris dengan nilai besar harus berbobot lebih besar, dan kolom persentase tidak membawa informasi bobot itu.

Yang seharusnya disimpan adalah komponen aditifnya: subtotal (pendapatan) dan biaya_pokok (atau margin_nilai, yaitu pendapatan dikurangi biaya). Persentase dihitung saat query, dari jumlah komponen:

```sql
SUM(margin_nilai) / NULLIF(SUM(subtotal), 0) AS margin_persen
```

Dengan cara ini angkanya benar pada tingkat agregasi mana pun (per produk, per bulan, per toko), dan NULLIF mencegah pembagian dengan nol.

## 3. Mengapa dim_tanggal dibangkitkan sampai 2029, padahal data transaksi hanya sampai tahun berjalan? Apa akibatnya bila kalender hanya dibangkitkan sepanjang rentang data yang ada?

Dimensi tanggal adalah kalender, bukan daftar tanggal transaksi. Sebaiknya ia mencakup rentang yang jauh melampaui data yang ada, karena:

Data masa depan akan datang: target penjualan, anggaran, jadwal promosi, dan prakiraan perlu menjadi pasangan dalam JOIN.
Dimensi dibangun sekali dan murah (sekitar 365 baris per tahun), jadi tidak ada alasan untuk membuatnya sempit.
Kunci tanggal bersifat tetap, sehingga fakta yang dimuat kemudian tidak membutuhkan perubahan dimensi.

Jika kalender hanya dibangkitkan sepanjang rentang data yang ada, akibatnya sama dengan soal nomor 1: transaksi yang tanggalnya di luar rentang (data masuk terlambat, tanggal salah ketik, atau data tahun berikutnya) tidak menemukan pasangan. Dengan INNER JOIN baris itu hilang diam-diam, dan dengan kunci asing pemuatan gagal. Selain itu, kalender yang dibangkitkan dari tanggal transaksi tidak memuat hari tanpa penjualan, sehingga laporan “penjualan per hari” tidak bisa menampilkan hari bernilai nol.

Saya perlu mengoreksi satu hal: contoh pembangkitan di jawaban saya sebelumnya mengambil rentang dari min dan max tanggal transaksi. Itu justru cara yang dipertanyakan soal ini. Ganti batasnya dengan tanggal tetap:

```sql
FROM generate_series('2020-01-01'::date, '2029-12-31'::date, interval '1 day') AS d
```
Sesuaikan tanggal awalnya agar mencakup transaksi paling awal di sumber.

Ketiga soal ini berkaitan: semuanya tentang menjaga agar baris fakta tidak hilang tanpa terlihat. Dalam jawaban Anda, penghubung itu layak disebut secara eksplisit.

