# Laporan Praktikum Modul 8 - Latihan 8.2

## Identitas
- Nama: Naufal Aziz Ferdian
- NIM: 124450116
- Kelas: RC
- Tanggal: 16 November 2026

## Tujuan
Membuktikan bahaya graf lineage yang bohong (silent failure) ketika nama tabel ditulis secara langsung alih-alih menggunakan fungsi ref(). Latihan ini juga menguji langkah pemulihan agar checkpoint terpenuhi.

## Lingkungan Praktikum
- DBMS: PostgreSQL 17
- Perkakas: dbt Core 1.11.15, Terminal mata kuliah, tab Lineage dbt
- Model yang diuji: fct_penjualan

## Langkah dan Hasil

**1. Modifikasi Kode (Membuat Kesalahan Sengaja)**
Pada file models/mart/fct_penjualan.sql, baris LEFT JOIN {{ ref('dim_produk') }} p saya ubah menjadi LEFT JOIN dbt_mart.dim_produk p.

**2. Menjalankan dbt build**
Saya menjalankan dbt build --project-dir modul-08-dbt. Hasil: dbt build BERHASIL dengan status Done. PASS=27 WARN=0 ERROR=0. (Angka 27 ini berasal dari 7 model dan 20 uji data). Uji relasi relationships_fct_penjualan_produk_key tetap lulus.

**3. Membuktikan Dampak pada Graf Lineage**
Saya menjalankan dbt docs generate dan membuka tab Lineage. Garis panah dari dim_produk ke fct_penjualan HILANG. Untuk membuktikan secara empiris bahwa graf terputus, saya menjalankan perintah:

    dbt --quiet ls --project-dir modul-08-dbt --select dim_produk+

Hasil: fct_penjualan tidak muncul dalam daftar. Ini membuktikan bahwa dbt benar-benar lupa dengan ketergantungan tersebut.

**4. Mengembalikan ke Bentuk Semula (Wajib)**
Kode dikembalikan menjadi {{ ref('dim_produk') }}. Untuk memverifikasi pemulihan, saya jalankan perintah yang sama:

    dbt --quiet ls --project-dir modul-08-dbt --select dim_produk+

Hasil: fct_penjualan muncul kembali dalam daftar, menandakan panah graf sudah pulih. Lineage kembali utuh. Saya juga menjalankan dbt build lagi dan mendapatkan hasil PASS=27.

## Analisis

**Mengapa Ini Berbahaya?**
Menulis nama tabel langsung menciptakan silent failure. Jika kita salah ketik nama kolom, build akan gagal. Namun, jika nama tabel yang ditulis langsung valid, query tetap berjalan sukses. Yang rusak adalah graf ketergantungannya. Jika di masa depan dim_produk berubah, fct_penjualan tidak akan dibangun ulang secara otomatis, sehingga data fakta menjadi usang (stale) tanpa pesan error.

**Bahaya pada Urutan Build (Kemungkinan Teoretis)**
Tanpa ref, dbt tidak tahu urutan build yang benar. Dengan 4 thread paralel, ada kemungkinan fct_penjualan dibangun lebih dulu sebelum dim_produk selesai, yang bisa menyebabkan pembacaan data lama atau error. (Catatan: Ini adalah penalaran berdasarkan cara kerja dbt, belum saya uji secara langsung).

**Keterbatasan Uji relationships**
Uji relasi yang lulus (PASS) hanya memeriksa apakah produk_key di fakta ada di dimensi. Uji itu tidak bisa mendeteksi apakah fct_penjualan membaca dari dim_produk lewat ref atau tidak. Inilah mengapa pemastian penulisan ref tetap menjadi tanggung jawab pengembang.

## Kesimpulan
Fungsi ref() bertindak sebagai penanda ketergantungan untuk membangun DAG. Menulis nama tabel langsung memang membuat query berjalan, tetapi menghancurkan integritas lineage. Aturan wajib menggunakan source() dan ref() tidak bisa ditawar dalam praktik dbt.

## Lampiran
### Tangkapan Layar Proses Merusak Kode
![Kode fct_penjualan yang dirusak](gambar/lampiran-8-2-kode-rusak.png)

### Tangkapan Layar Hasil dbt build (PASS=27)
![Log dbt build tetap sukses meski tanpa ref](gambar/lampiran-8-2-log-build.png)

### Tangkapan Layar Lineage yang Terputus
![Garis dari dim_produk ke fct_penjualan hilang](gambar/lampiran-8-2-lineage-terputus.png)
