# catatan-lineage.md

## Identitas

- Nama: Hasan Nur Ramadhan
- NIM: 124450013
- Kelas: Pergudangan Data
- Tanggal: 16 Oktober 2026

## Tujuan

Mencatat hasil penelusuran graf lineage proyek dbt NusaMart: model apa yang menjadi hulu dan hilir dari model-model kunci, serta model apa yang akan ikut rusak bila `stg_penjualan` diubah.

## Lingkungan Praktikum

- Sistem Operasi: Windows 11
- dbt Core: 1.11.15
- Adapter: postgres=1.11.0
- Database: PostgreSQL 17, port 5434, database `nusamart_dw`
- Direktori proyek: `modul-08-dbt/`

## Langkah dan Hasil

### Hilir dari `stg_penjualan`

Perintah:

```
dbt ls --project-dir modul-08-dbt --select stg_penjualan+
```

Keluaran:

```
nusamart.mart.fct_penjualan
nusamart.staging.stg_penjualan
nusamart.staging.not_null_stg_penjualan_tanggal_transaksi
nusamart.staging.not_null_stg_penjualan_transaksi_id
```

### Hulu dari `fct_penjualan`

Perintah:

```
dbt ls --project-dir modul-08-dbt --select +fct_penjualan
```

Keluaran:

```
nusamart.mart.dim_audit
nusamart.mart.dim_produk
nusamart.mart.dim_toko
nusamart.mart.fct_penjualan
nusamart.staging.stg_penjualan
nusamart.staging.stg_produk
nusamart.staging.stg_toko
source:nusamart.nusamart.audit_muat
source:nusamart.nusamart.penjualan_gabungan
source:nusamart.nusamart.produk_gabungan
source:nusamart.nusamart.toko_gabungan
nusamart.mart.accepted_values_dim_audit_status_mutu__lengkap__ada_selisih__gagal__tidak_diketahui
nusamart.mart.not_null_dim_audit_audit_key
nusamart.mart.not_null_dim_produk_produk_id
nusamart.mart.not_null_dim_produk_produk_key
nusamart.staging.not_null_stg_penjualan_tanggal_transaksi
nusamart.staging.not_null_stg_penjualan_transaksi_id
nusamart.mart.unique_dim_audit_audit_key
nusamart.mart.unique_dim_produk_produk_key
```

### Model yang Ikut Rusak bila `stg_penjualan` Diubah

Berdasarkan keluaran `stg_penjualan+`, model dan node yang langsung bergantung pada `stg_penjualan` adalah:

- `fct_penjualan` — satu-satunya model mart yang membaca `stg_penjualan` lewat `ref`
- `not_null_stg_penjualan_tanggal_transaksi` — uji yang terpasang pada kolom `tanggal_transaksi`
- `not_null_stg_penjualan_transaksi_id` — uji yang terpasang pada kolom `transaksi_id`

Artinya, bila `stg_penjualan` diubah (misalnya kolom diganti nama atau logika saringan berubah), tiga node itu perlu dibangun atau dijalankan ulang. Model dimensi (`dim_produk`, `dim_toko`, `dim_audit`) tidak terpengaruh karena tidak membaca `stg_penjualan`.

## Analisis

Graf lineage menunjukkan bahwa `fct_penjualan` memiliki empat hulu staging sekaligus: `stg_penjualan`, `stg_produk` (lewat `dim_produk`), `stg_toko` (lewat `dim_toko`), dan `audit_muat` (lewat `dim_audit`). Perubahan pada salah satu staging berpotensi mengubah isi fakta, dan dbt dapat menentukan secara otomatis model mana yang perlu dibangun ulang lewat seleksi `stg_penjualan+`.

Data test juga muncul sebagai node dalam graf. Ini berarti dbt memperlakukan uji sebagai bagian dari DAG, bukan proses terpisah — sehingga bila kolom yang diuji berubah, ujinya ikut terjadwal ulang.

## Kesimpulan

Lineage graf dbt memperlihatkan dengan tepat model mana yang akan terdampak bila `stg_penjualan` diubah, tanpa perlu membaca seluruh kode secara manual. Penelusuran ke hilir (`stg_penjualan+`) memberi daftar yang perlu dibangun ulang; penelusuran ke hulu (`+fct_penjualan`) memberi gambaran lengkap ketergantungan `fct_penjualan` dari source hingga mart.

## Lampiran

- `lineage.png` — tangkapan layar graf lineage dari DSWorkbench atau `dbt docs serve`
- Keluaran `dbt ls` tercantum di bagian Langkah dan Hasil
