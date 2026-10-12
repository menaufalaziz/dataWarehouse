# Skema Bintang 2: Penjualan

## Pernyataan grain

Satu baris `fakta_penjualan` mewakili satu butir produk pada satu struk di satu toko.
(Sesuaikan dengan pernyataan grain di `ddl.sql`.)

## Diagram

```mermaid
erDiagram
    dim_tanggal ||--o{ fakta_penjualan : "tanggal_key"
    dim_produk  ||--o{ fakta_penjualan : "produk_key"
    dim_toko    ||--o{ fakta_penjualan : "toko_key"

    fakta_penjualan {
        int tanggal_key FK
        int produk_key FK
        int toko_key FK
        text nomor_struk "dimensi degenerat"
        numeric kuantitas "ukuran"
        numeric subtotal "ukuran"
    }

    dim_tanggal {
        int tanggal_key PK
        smallint tahun
        text tahun_bulan
        boolean akhir_pekan
    }

    dim_produk {
        int produk_key PK
        text sku
        text nama_produk
        text kategori "boleh NULL"
    }

    dim_toko {
        int toko_key PK
        text tipe_toko
        text provinsi
    }
```

## Tabel fakta

| Kolom | Peran | Keterangan |
|---|---|---|
| `tanggal_key` | kunci asing | ke `dim_tanggal` |
| `produk_key` | kunci asing | ke `dim_produk` |
| `toko_key` | kunci asing | ke `dim_toko` |
| `nomor_struk` | dimensi degenerat | nomor struk disimpan di fakta, tanpa tabel dimensi sendiri |
| `kuantitas` | ukuran | aditif, jumlah unit terjual |
| `subtotal` | ukuran | aditif, nilai penjualan baris |

`nomor_struk` hanya unik per toko, sehingga jumlah struk dihitung dengan
`COUNT(DISTINCT (toko_key, nomor_struk))`.

## Dimensi

| Dimensi | Atribut yang dipakai query | Dipakai untuk |
|---|---|---|
| `dim_tanggal` | `tahun`, `tahun_bulan`, `akhir_pekan` | filter 2024, pengelompokan bulanan, hari kerja vs akhir pekan |
| `dim_produk` | `sku`, `nama_produk`, `kategori` | pengelompokan per kategori dan peringkat produk |
| `dim_toko` | `tipe_toko`, `provinsi` | filter Lampung, pengelompokan per tipe toko |

`kategori` bisa bernilai NULL, sehingga query memakai `COALESCE(..., '(tanpa kategori)')`
agar produk tanpa kategori tidak hilang dari hasil.

## Pemetaan query ke skema

| Query | Fakta | Dimensi | Pertanyaan |
|---|---|---|---|
| Q1 | `subtotal`, `kuantitas` | produk, tanggal | penjualan per kategori per bulan pada 2024 |
| Q2 | `subtotal`, `kuantitas` | produk, toko | 10 produk teratas di Lampung |
| Q3 | `subtotal`, `nomor_struk` | toko, tanggal | hari kerja lawan akhir pekan per tipe toko |
