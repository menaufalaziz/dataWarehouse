# Catatan Lineage Modul 08

## Identitas

- Nama: Naufal Aziz Ferdian
- NIM: 124450116
- Kelas: RC
- Tanggal: 16 November 2026

## Analisis Lineage

Berdasarkan perintah `dbt ls --select stg_penjualan+` yang dijalankan pada terminal, jika model `stg_penjualan` diubah (misalnya menambah atau mengganti nama kolom), maka model yang akan ikut terpengaruh atau rusak adalah **`fct_penjualan`**. 

Hal ini karena `fct_penjualan` menggunakan `ref('stg_penjualan')` sebagai sumber datanya. Jika kolom yang diubah tidak digunakan di `fct_penjualan`, build tetap berhasil. Namun, jika kolom yang diubah adalah kolom yang dibutuhkan (seperti `produk_id`, `kuantitas`, dll), maka build `fct_penjualan` akan gagal.

Model dimensi (`dim_produk`, `dim_toko`, `dim_audit`) tidak terpengaruh karena mereka tidak membaca dari `stg_penjualan`. Selain `fct_penjualan`, uji data (data tests) yang terkait dengan `stg_penjualan` (seperti `not_null_stg_penjualan_transaksi_id`) juga akan ikut dijalankan ulang jika `stg_penjualan` diubah.

## Bukti dari Terminal

Perintah:
```bash
dbt --quiet ls --project-dir modul-08-dbt --resource-type model --select stg_penjualan+

Keluaran:
    nusamart.mart.fct_penjualan
    nusamart.staging.stg_penjualan
