# Pre-lab
> by : Naufal Aziz Ferdian


## 1. Pastikan ekstensi btree_gist aktif pada nusamart_dw. Workbench mengaktifkannya saat menyiapkan server dw; perintah di bawah aman dijalankan ulang dan hanya menampilkan versinya. Ekstensi ini aktif per basis data, sehingga basis data lain yang Anda buat sendiri perlu mengaktifkannya lagi.

```sql
CREATE EXTENSION IF NOT EXISTS btree_gist;
SELECT extname, extversion FROM pg_extension WHERE extname = 'btree_gist';
```

#	extname	extversion
1	btree_gist	1.7

## 2. Bila Modul 2 belum selesai, jalankan blok-blok Praktikum Terbimbing Modul 2 Bagian A sampai C secara berurutan sehingga keempat tabel skema bintang, tabel staging, dan schema asing src_oltp tersedia dan terisi.

## 3. Siapkan jawaban atas pertanyaan berikut pada modul-03-scd2/pre-lab.md:

a. Pada Modul 2, produk_id dideklarasikan UNIQUE di dim_produk. Setelah dimensi menyimpan beberapa versi per produk, apa yang harus terjadi pada constraint itu?
onstraint itu harus dihapus. Setelah satu produk punya beberapa versi, produk_id (business key) akan muncul di banyak baris, sehingga UNIQUE pasti dilanggar. Gantinya:
```sql
ALTER TABLE dim_produk DROP CONSTRAINT dim_produk_produk_id_key;  

CREATE UNIQUE INDEX uq_dim_produk_current
    ON dim_produk (produk_id)
    WHERE is_current;
```



Pakai surrogate key (produk_key, mis. GENERATED ALWAYS AS IDENTITY) sebagai primary key. Tabel fakta mereferensikan kolom ini, bukan produk_id.
Jaga keunikan versi dengan UNIQUE (produk_id, tanggal_mulai).
Jaga agar hanya satu versi yang aktif per produk dengan partial unique index:
b. Bila kolom nama_produk salah eja dan diperbaiki, apakah layak dibuatkan versi baru? Jelaskan singkat.

Tidak layak dibuatkan versi baru. SCD-2 dipakai untuk perubahan yang nyata di dunia bisnis dan perlu dipertahankan historinya, misalnya kategori atau segmen harga berubah. Salah eja adalah koreksi kesalahan data, bukan perubahan atribut produk. Jika dibuat versi baru, nama yang salah tetap tersimpan di histori dan laporan bisa menampilkan dua nama untuk produk yang sama. Perbaiki dengan menimpa (perilaku Type 1) pada semua versi produk tersebut:

```sql
UPDATE dim_produk
SET nama_produk = 'Nama Benar'
WHERE produk_id = 'P001';
```

c. Berapa baris dim_produk Anda saat ini? Catat angkanya sebagai pembanding setelah pemuatan SCD-2.

Angka itu hanya bisa dilihat dari database Anda. Jalankan sebelum pemuatan SCD-2:

```sql
SELECT COUNT(*) AS total_baris,
       COUNT(DISTINCT produk_id) AS total_produk
FROM dim_produk;
```

#	total_baris	total_produk
1	180000	180000
