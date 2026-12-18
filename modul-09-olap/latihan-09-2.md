# Laporan Praktikum Modul 9 - Latihan 9.2

## Identitas
- Nama: Dimas Arya Ramadhan
- NIM: 124450118
- Kelas: RC
- Tanggal: 23 November 2026

## Tujuan
Membuktikan bahaya penggunaan `COALESCE` tanpa fungsi `GROUPING` pada query `ROLLUP`, yang dapat membuat baris subtotal tidak terbedakan dari baris data asli yang kosong, serta menunjukkan cara memperbaikinya.

## Lingkungan Praktikum
- DBMS: PostgreSQL 17
- Perkakas: Studio Data DSWorkbench
- Tabel: `gudang.fakta_penjualan`, `gudang.dim_toko`, `gudang.dim_tanggal`

## Langkah dan Hasil

### 1. Query ROLLUP Tanpa GROUPING
Saya menjalankan query dengan `COALESCE` tanpa `GROUPING` dengan filter `dt.tahun = 2024`.

```sql
SELECT COALESCE(dtk.provinsi, 'Tidak Diketahui') AS provinsi,
       COALESCE(dtk.kota, 'Tidak Diketahui')     AS kota,
       SUM(f.subtotal) AS nilai_penjualan
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_toko    dtk ON dtk.toko_key   = f.toko_key
JOIN   gudang.dim_tanggal dt  ON dt.tanggal_key = f.tanggal_key
WHERE  dt.tahun = 2024
GROUP  BY ROLLUP (dtk.provinsi, dtk.kota)
ORDER  BY provinsi, kota;
```

Hasilnya ada 31 baris dengan total Rp16.008.162.127,71. Dari jumlah tersebut, terdapat 8 baris berlabel 'Tidak Diketahui', dengan rincian:

- 7 baris berlabel 'Tidak Diketahui' pada kolom `kota` (subtotal untuk 7 provinsi).
- 1 baris berlabel 'Tidak Diketahui' pada kolom `provinsi` dan `kota` (grand total nasional).

Karena `ORDER BY` memakai alias hasil `COALESCE`, baris-baris tersebut tersebar di antara baris data asli menurut urutan alfabet, sehingga makin sulit dikenali sebagai baris ringkasan.

### 2. Query ROLLUP dengan GROUPING
Saya menjalankan query pembanding yang menyertakan `GROUPING` untuk membedakan baris subtotal dari data asli.

```sql
SELECT CASE WHEN GROUPING(dtk.provinsi) = 1 THEN 'SELURUH INDONESIA'
            ELSE COALESCE(dtk.provinsi, 'Tidak Diketahui') END AS provinsi,
       CASE WHEN GROUPING(dtk.kota) = 1 THEN 'Seluruh provinsi'
            ELSE COALESCE(dtk.kota, 'Tidak Diketahui') END      AS kota,
       SUM(f.subtotal) AS nilai_penjualan,
       GROUPING(dtk.provinsi) + GROUPING(dtk.kota) AS tingkat
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_toko    dtk ON dtk.toko_key   = f.toko_key
JOIN   gudang.dim_tanggal dt  ON dt.tanggal_key = f.tanggal_key
WHERE  dt.tahun = 2024
GROUP  BY ROLLUP (dtk.provinsi, dtk.kota)
ORDER  BY tingkat DESC, provinsi, kota;
```

Hasilnya:

- Baris ke-1: `tingkat = 2` (grand total nasional).
- Baris ke-2 sampai ke-8: `tingkat = 1` (subtotal provinsi).
- Baris ke-9 sampai ke-31: `tingkat = 0` (data kota asli).

Hitungan 1 (grand total) + 7 (subtotal provinsi) + 23 (data kota asli) = 31 baris, cocok dengan jumlah baris versi tanpa `GROUPING`.

## Analisis

### Berapa Baris 'Tidak Diketahui' dan Mana yang Subtotal?
Terdapat 8 baris berlabel 'Tidak Diketahui'. Tujuh di antaranya adalah subtotal provinsi (muncul pada kolom `kota`), dan satu baris adalah grand total nasional (muncul pada kolom `provinsi` dan `kota`).

### Kesalahan Tafsir yang Paling Mungkin
Tanpa `GROUPING`, pembaca laporan akan melihat 8 baris 'Tidak Diketahui' dan mengira ada data toko yang tidak terdata. Dampak yang lebih konkret ada pada angka:

- **Salah tafsir data hilang.** Manajer bisa mengira ada 7 kota yang datanya tidak lengkap, lalu menugaskan tim untuk mencari data yang sebenarnya sudah lengkap.
- **Double counting.** Baris subtotal dan grand total tampil seperti baris data biasa. Jika kolom `nilai_penjualan` dijumlahkan ulang (misalnya di spreadsheet), subtotal dan grand total ikut terhitung bersama baris kota, sehingga angka penjualan menjadi berlipat.
- **Grand total terbaca sebagai entitas.** Baris grand total (Rp16.008.162.127,71) bisa disangka sebagai satu entitas dengan penjualan terbesar, padahal itu jumlah seluruh baris lain.

### Bukti Data Asli dan Risiko Struktural
Untuk memastikan tidak ada data asli yang kosong, saya menjalankan:

```sql
SELECT COUNT(*) FROM gudang.dim_toko WHERE provinsi IS NULL OR kota IS NULL;
```

Hasilnya 0, artinya tidak ada nilai `NULL` pada `provinsi` maupun `kota` di dimensi toko. Saya juga menjalankan:

```sql
SELECT SUM(nilai_penjualan) FROM mart.v_penjualan_bulanan
WHERE tahun = 2024 AND provinsi IS NULL;
```

Hasilnya `NULL`, karena tidak ada baris yang cocok (`SUM` atas himpunan kosong mengembalikan `NULL`). Untuk memastikan tidak ada fakta yang menunjuk ke baris unknown, saya juga menjalankan:

```sql
SELECT COUNT(*) FROM gudang.fakta_penjualan WHERE toko_key = -1;
-- hasil: 0
```

Dengan demikian, pada dataset ini seluruh 8 baris 'Tidak Diketahui' murni merupakan baris subtotal.

Meskipun demikian, bahaya yang diilustrasikan Latihan 9.2 tetap nyata secara struktural. Di `dim_toko` terdapat baris unknown (kunci −1, dari Modul 5) yang berlabel **teks** 'Tidak Diketahui', bukan `NULL`, sehingga sama persis dengan label hasil `COALESCE`. Jika suatu hari pipeline memuat fakta yang menunjuk kunci −1, data asli tersebut akan tampil dengan label yang sama seperti subtotal, dan tanpa `GROUPING` keduanya benar-benar tidak terbedakan. Latihan ini membuktikan risiko tersebut sebelum terjadi.

### Perbandingan Setelah GROUPING
Setelah `GROUPING` digunakan, label subtotal berubah menjadi 'Seluruh provinsi' dan 'SELURUH INDONESIA', sedangkan baris data asli tetap memiliki label aslinya. Kolom `tingkat` juga memberi penanda eksplisit jenis baris (0 = data kota, 1 = subtotal provinsi, 2 = grand total), sehingga tidak ada lagi kebingungan antara baris ringkasan dan data asli.

## Kesimpulan
Penggunaan `COALESCE` tanpa `GROUPING` pada `ROLLUP` menghasilkan subtotal yang tidak terbedakan dari data kosong. Pada dataset saat ini kebetulan tidak ada data asli yang kosong, tetapi baris unknown di `dim_toko` memiliki label teks yang sama dengan label `COALESCE`, sehingga risiko ini bersifat struktural dan dapat termaterialisasi kapan saja. `GROUPING` wajib digunakan untuk memisahkan baris ringkasan dari data asli agar laporan tidak menyesatkan pembaca dan angka tidak terhitung ganda.

## Lampiran

**Hasil Query Tanpa GROUPING (8 Baris 'Tidak Diketahui')**

![Hasil query tanpa GROUPING](gambar/lampiran-9-2-tanpa-grouping.png)

**Hasil Query Dengan GROUPING (Label Terpisah)**

![Hasil query dengan GROUPING](gambar/lampiran-9-2-dengan-grouping.png)