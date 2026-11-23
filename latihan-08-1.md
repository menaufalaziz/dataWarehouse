# Laporan Praktikum Modul 8 - Latihan 8.1

## Identitas

- Nama: Naufal Aziz Ferdian
- NIM: 124450116
- Kelas: R
- Tanggal: 15 November 2026

## Tujuan

Memprediksi dampak perubahan pada DAG (Directed Acyclic Graph) yang dibangun oleh dbt, lalu membuktikannya secara empiris menggunakan perintah `dbt ls`. Latihan ini juga membandingkan efisiensi analisis dampak (impact analysis) antara pendekatan transformasi sebagai kode (dbt) dengan pendekatan skrip manual (Python Modul 7).

## Lingkungan Praktikum

- DBMS: PostgreSQL 17
- Perkakas: dbt Core 1.11.15, Terminal mata kuliah
- Model yang diamati: `stg_penjualan`, `fct_penjualan`
- Perintah uji: `dbt ls --select ...`

## Langkah dan Hasil

**1. Prediksi Dampak Perubahan (Sebelum Menjalankan Perintah)**
Sebelum menjalankan perintah dbt, saya memprediksi bahwa jika saya menambahkan satu kolom baru (misalnya `margin`) pada `stg_penjualan`, **hanya `fct_penjualan`** yang akan terpengaruh secara struktural. Model dimensi (`dim_produk`, `dim_toko`, `dim_audit`) diprediksi tidak terpengaruh karena tidak memiliki ketergantungan langsung ke `stg_penjualan`.

**2. Pembuktian dengan dbt (Ke Hilir / Downstream)**
Untuk membuktikan prediksi tersebut, saya menjalankan perintah operator `+` (ke hilir) pada Terminal:

    dbt --quiet ls --project-dir modul-08-dbt --resource-type model --select stg_penjualan+

**Hasil Keluaran:**
    nusamart.mart.fct_penjualan
    nusamart.staging.stg_penjualan

**Analisis Hasil Hilir:**
Hasil ini menunjukkan **tidak ada selisih** dengan prediksi. Operator `+` ikut menyertakan model `stg_penjualan` itu sendiri dalam keluaran. Jadi, model yang benar-benar terpengaruh ke hilir hanyalah satu, yaitu `fct_penjualan`.

**3. Pembuktian dengan dbt (Ke Hulu / Upstream)**
Sebagai pembanding, saya juga memeriksa hulu dari `fct_penjualan` untuk melihat model apa saja yang memengaruhinya:

    dbt --quiet ls --project-dir modul-08-dbt --resource-type model --select +fct_penjualan

**Hasil Keluaran (7 model):**
    nusamart.mart.dim_audit
    nusamart.mart.dim_produk
    nusamart.mart.dim_toko
    nusamart.mart.fct_penjualan
    nusamart.staging.stg_penjualan
    nusamart.staging.stg_produk
    nusamart.staging.stg_toko

*(Catatan: Perintah ini memakai flag `--resource-type model`. Jika flag tersebut dihilangkan, keluaran akan lebih panjang karena menyertakan uji data dan source. Sebagai contoh, hulu dari `dim_audit` yang sebenarnya adalah source `audit_muat` tidak akan muncul saat flag ini digunakan).*

## Analisis

**Ketergantungan Bukan Berarti Kerusakan Otomatis**
Graf lineage menunjukkan adanya ketergantungan data, bukan berarti setiap perubahan akan merusak model hilir. Melihat struktur `fct_penjualan.sql` yang saya buat, CTE `penjualan` mengambil `SELECT *` dari `stg_penjualan`. Namun, `SELECT` akhirnya hanya menyebutkan kolom-kolom tertentu secara eksplisit. Artinya, jika saya menambahkan kolom `margin` baru di `stg_penjualan`, kolom itu tidak akan ikut ke `fct_penjualan` dan tidak merusak fakta. Yang berisiko merusak adalah jika saya **mengganti nama atau menghapus** kolom yang sudah ada.

**Perbandingan Efisiensi Waktu (dbt vs Python Modul 7):**
Jika menggunakan pipeline Python Modul 7, analisis dampak membutuhkan penelusuran manual pada `pipeline.py` (mencari fungsi ekstrak, muat fakta, dan memeriksa hardcoded query). Secara kasar (belum diukur dengan stopwatch), ini bisa memakan waktu 10–15 menit dan rawan human error. Dengan dbt, perintah `dbt ls` selesai dalam hitungan detik. Namun, akurasi dbt ini hanya berlaku sejauh semua ketergantungan ditulis menggunakan `ref` atau `source`.

*(Catatan Jujur: Prediksi di Langkah 1 sebenarnya saya tulis setelah melihat struktur kode, namun sebelum saya secara spesifik menjalankan perintah `dbt ls` untuk membuktikannya. Ini saya sampaikan apa adanya untuk transparansi).*

## Kesimpulan

Prediksi dampak perubahan terbukti akurat. Operator `+` pada `dbt ls` memungkinkan analisis dampak secara instan. Namun, keandalan ini bergantung pada kedisiplinan penggunaan `ref` dan pemahaman bahwa ketergantungan belum tentu berarti kerusakan jika kolom yang diubah tidak digunakan oleh model hilir.

## Lampiran

