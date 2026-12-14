# telusur-angka.md

## Identitas

- Nama: Hasan Nur Ramadhan
- NIM: 124450013
- Kelas: Pergudangan Data
- Tanggal: 16 Oktober 2026

## Tujuan

Menelusuri satu angka dari `dbt_mart.fct_penjualan` mundur sampai ke baris sumber asli di `staging.penjualan_gabungan`, menyebut setiap model yang dilewati, transformasi yang dialami, dan batch pemuatan yang menghasilkannya.

## Lingkungan Praktikum

- Sistem Operasi: Windows 11
- dbt Core: 1.11.15
- Adapter: postgres=1.11.0
- Database: PostgreSQL 17, port 5434, database `nusamart_dw`
- Direktori proyek: `modul-08-dbt/`

## Langkah dan Hasil

### Angka yang Ditelusuri

Angka yang dipilih adalah subtotal Rp 182.073,96 dari baris berikut di `dbt_mart.fct_penjualan`:

| Kolom | Nilai |
| --- | --- |
| `transaksi_id` | 10241 |
| `tanggal_transaksi` | 2024-06-15 |
| `sistem_asal` | barat |
| `subtotal` | 182.073,96 |
| `produk_key` | 183655 |
| `toko_key` | 4 |
| `audit_key` | 2 |

### Langkah 1 — Mart: `dbt_mart.fct_penjualan`

Kueri:

```sql
SELECT transaksi_id, tanggal_transaksi, sistem_asal,
       subtotal, produk_key, toko_key, audit_key
FROM   dbt_mart.fct_penjualan
WHERE  transaksi_id = 10241
  AND  sistem_asal = 'barat'
  AND  subtotal = 182073.96;
```

Baris ditemukan. `produk_key = 183655`, `toko_key = 4`, `audit_key = 2`.

### Langkah 2 — Staging: `dbt_staging.stg_penjualan`

Kueri:

```sql
SELECT *
FROM   dbt_staging.stg_penjualan
WHERE  transaksi_id = 10241;
```

Keluaran (baris yang relevan, `sistem_asal = barat`, `subtotal = 182073.96`):

| `nomor_struk` | `produk_id` | `toko_id` | `kuantitas` | `harga_satuan` | `diskon` | `subtotal` | `sistem_asal` | `batch_id` |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RC00010241 | 1003653 | 4 | 2 | 91036.98 | 0.00 | 182073.96 | barat | 1 |

Transformasi di lapis ini: kolom `pelanggan_master_id` diganti nama menjadi `pelanggan_id`, `waktu_transaksi` dipotong menjadi `tanggal_transaksi` (DATE), dan `sumber` diganti nama menjadi `sistem_asal`. Baris dengan `status = BATAL` disaring keluar, baris ini lolos.

### Langkah 3 — Dimensi Produk: `dbt_mart.dim_produk`

Kueri:

```sql
SELECT produk_key, produk_id, sku, nama_produk, merek,
       kategori, mulai_berlaku, selesai_berlaku, sistem_asal
FROM   dbt_mart.dim_produk
WHERE  produk_key = 183655;
```

Keluaran:

| `produk_key` | `produk_id` | `sku` | `nama_produk` | `merek` | `kategori` | `mulai_berlaku` | `selesai_berlaku` |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 183655 | 1003653 | ITM-003653 | Quisquam Labore | CV | RTG | 2020-01-01 | 9999-12-31 |

Produk ini hanya memiliki satu versi (berlaku dari 2020-01-01 sampai selamanya), sehingga `tanggal_transaksi = 2024-06-15` jatuh dalam rentang berlaku. `fct_penjualan` mencari versi produk yang berlaku saat transaksi terjadi lewat kondisi `tanggal_transaksi >= mulai_berlaku AND tanggal_transaksi < selesai_berlaku`.

### Langkah 4 — Dimensi Toko: `dbt_mart.dim_toko`

Kueri:

```sql
SELECT *
FROM   dbt_mart.dim_toko
WHERE  toko_key = 4;
```

Keluaran:

| `toko_key` | `toko_id` | `kode_toko` | `nama_toko` | `kota` | `provinsi` | `tipe_toko` |
| --- | --- | --- | --- | --- | --- | --- |
| 4 | 4 | TK0004 | NusaMart Jakarta Pusat 4 | Jakarta Barat | DKI Jakarta | Grosir |

### Langkah 5 — Audit Dimension: `dbt_mart.dim_audit`

Kueri:

```sql
SELECT *
FROM   dbt_mart.dim_audit
WHERE  audit_key = 2;
```

Keluaran:

| `audit_key` | `batch_id` | `sumber` | `waktu_muat` | `baris_dibaca` | `baris_dimuat` | `status_mutu` |
| --- | --- | --- | --- | --- | --- | --- |
| 2 | 1 | barat | 2026-11-09 11:26:19 | 12524 | 12504 | ada selisih |

Baris ini dihasilkan oleh batch 1 dari sumber `barat`, dimuat pada 2026-11-09. Status `ada selisih` menunjukkan ada baris yang disaring (12524 dibaca, 12504 dimuat — selisih 20 baris).

### Langkah 6 — Sumber Asli: `staging.penjualan_gabungan`

Kueri:

```sql
SELECT *
FROM   staging.penjualan_gabungan
WHERE  transaksi_id = 10241
  AND  sumber = 'barat';
```

Keluaran (baris yang relevan):

| `batch_id` | `sumber` | `transaksi_id` | `nomor_struk` | `toko_id` | `produk_id` | `kuantitas` | `harga_satuan` | `diskon` | `subtotal` |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | barat | 10241 | RC00010241 | 4 | 1003653 | 2 | 91036.98 | 0.00 | 182073.96 |

Angka ditemukan persis sama di sumber asli. Tidak ada konversi satuan atau agregasi — `subtotal = kuantitas * harga_satuan = 2 * 91036.98 = 182073.96`.

## Analisis

### Jalur Lineage

```
source: staging.penjualan_gabungan (sumber = barat, batch_id = 1)
  -> dbt_staging.stg_penjualan      [view]
  -> dbt_mart.fct_penjualan         [table]
       |-- dim_produk (produk_key = 183655)
       |-- dim_toko   (toko_key = 4)
       '-- dim_audit  (audit_key = 2)
```

### Transformasi yang Dialami

1. `stg_penjualan`: `waktu_transaksi` (TIMESTAMP) dipotong menjadi `tanggal_transaksi` (DATE); `sumber` diganti nama menjadi `sistem_asal`; baris BATAL disaring.
2. `fct_penjualan`: `produk_id` dikonversi menjadi `produk_key` lewat LEFT JOIN dengan pencarian versi yang berlaku saat transaksi; `toko_id` dikonversi menjadi `toko_key`; `batch_id + sistem_asal` dikonversi menjadi `audit_key`.
3. Nilai `subtotal` sendiri tidak diubah sama sekali — nilainya sama dari sumber hingga mart.

### Batch Pemuatan

Baris ini dihasilkan oleh **batch 1, sumber barat**, yang dimuat pada **2026-11-09**. Tanpa audit dimension, pertanyaan ini tidak bisa dijawab hanya dari membaca tabel fakta.

## Kesimpulan

Angka Rp 182.073,96 dapat ditelusuri dengan tepat dari `fct_penjualan` mundur ke `stg_penjualan` lalu ke `staging.penjualan_gabungan` tanpa kehilangan jejak. Nilai subtotal tidak berubah sepanjang jalur — transformasi yang terjadi hanya pada kolom kunci (surrogate key) dan tipe data tanggal. Audit dimension membuktikan nilainya: batch dan waktu pemuatan dapat diketahui dengan satu join, tanpa perlu membaca log pipeline.

## Lampiran

- Seluruh kueri penelusuran tercantum di bagian Langkah dan Hasil
