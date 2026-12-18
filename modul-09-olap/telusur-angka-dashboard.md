# Telusur Angka Dashboard

| Komponen | Isi |
|---|---|
| Nama | Naufal Aziz Ferdian |
| NIM | 124450116 |
| Kelas | RC |
| Tanggal | 25 November 2026 |

## Tujuan

Membuktikan bahwa angka yang ditampilkan pada dashboard (Chart 1) dapat ditelusuri kembali secara berurutan sampai ke tabel fakta (`fakta_penjualan`) tanpa ada selisih.

## Angka yang Ditelusuri

Nilai penjualan Provinsi Lampung pada Juni 2024.

## Langkah Penelusuran dan Bukti

### 1. Lapisan Dashboard (Chart 1)

Saya menjalankan fungsi `dashboard.bangun(periode=(202406, 202406), provinsi="Lampung")` di notebook. Angka total yang tampil pada Chart 1 adalah:

**Rp263.667.778,44**

### 2. Lapisan Dataset CSV

Saya membaca berkas `ds-penjualan-bulanan.csv` dan memfilternya:

```python
import pandas as pd
bulanan = pd.read_csv("modul-09-olap/ds-penjualan-bulanan.csv")
lampung = bulanan[(bulanan.tahun_bulan == 202406) & (bulanan.provinsi == "Lampung")]
print(lampung.nilai_penjualan.sum())
```

**Hasil:** `263667778.44`

### 3. Lapisan View Mart (SQL)

Saya menjalankan kueri di Studio Data:

```sql
-- @dw
SELECT SUM(nilai_penjualan) AS nilai_penjualan
FROM   mart.v_penjualan_bulanan
WHERE  tahun_bulan = 202406 AND provinsi = 'Lampung';
```

**Hasil:** `263667778.44`

### 4. Lapisan Tabel Fakta (SQL)

Saya menjalankan kueri langsung ke tabel fakta tanpa lewat view mart:

```sql
-- @dw
SELECT SUM(f.subtotal) AS nilai_penjualan, COUNT(*) AS baris_fakta
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_toko    dtk ON dtk.toko_key   = f.toko_key
JOIN   gudang.dim_tanggal dt  ON dt.tanggal_key = f.tanggal_key
WHERE  dt.tahun_bulan = 202406 AND dtk.provinsi = 'Lampung';
```

**Hasil:** `nilai_penjualan = 263667778.44`, `baris_fakta = 703`

### Ringkasan

| Lapisan | Sumber | Nilai |
|---|---|---:|
| 1 | Dashboard (Chart 1) | 263.667.778,44 |
| 2 | Dataset CSV | 263.667.778,44 |
| 3 | View mart | 263.667.778,44 |
| 4 | Tabel fakta (703 baris) | 263.667.778,44 |

## Kesimpulan

Keempat lapisan menghasilkan angka yang sama persis sampai sen: **Rp263.667.778,44** dari **703 baris fakta**. Tidak ada selisih antara dashboard, dataset, view mart, dan tabel fakta. Ini membuktikan bahwa angka dashboard valid dan dapat dipertanggungjawabkan (*traceable*) sampai ke data mentah.
