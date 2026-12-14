# Bukti Data Sumber Tidak Diubah

## 1. Prinsip

Batch harian **ditambahkan** (`append`) ke sumber pada pre-lab. Itu adalah pemuatan data baru, bukan perubahan data lama. Sesudah itu, seluruh tindakan Modul 10—profiling, uji dbt, karantina, dan rekonsiliasi—hanya membaca sumber atau menulis ke gudang (`nusamart_dw`).

Tidak pernah dijalankan perintah `UPDATE`, `DELETE`, `TRUNCATE`, atau `DROP` pada `nusamart.transaksi` maupun `nusamart.transaksi_item`.

## 2. Percobaan yang ditolak

Peran `praktikum` sengaja tidak memiliki hak tulis pada tabel sumber:

```text
psql -X -p 5433 -d nusamart_oltp -f load-modul10-batch.sql
ERROR:  permission denied for table transaksi
```

Batch akhirnya dimuat melalui mekanisme loader Workbench dengan kredensial admin, dalam satu transaksi berisi dua `COPY`. Kredensial tidak disalin ke dalam proyek.

## 3. Keadaan baris lama

Query dijalankan pada sumber `localhost:5433` / `nusamart_oltp`:

```sql
SELECT 'transaksi.baris_lama' AS pemeriksaan, COUNT(*)::TEXT AS nilai
FROM nusamart.transaksi WHERE transaksi_id <= 34986
UNION ALL
SELECT 'transaksi.id_min/id_max_lama', MIN(transaksi_id) || '/' || MAX(transaksi_id)
FROM nusamart.transaksi WHERE transaksi_id <= 34986
UNION ALL
SELECT 'transaksi.hash_lama',
       md5(string_agg(transaksi_id || '|' || waktu_transaksi || '|' || status,
                      ',' ORDER BY transaksi_id))
FROM nusamart.transaksi WHERE transaksi_id <= 34986
UNION ALL
SELECT 'transaksi.baris_batch', COUNT(*)::TEXT
FROM nusamart.transaksi WHERE transaksi_id > 34986
UNION ALL
SELECT 'transaksi.id_batch', MIN(transaksi_id) || '/' || MAX(transaksi_id)
FROM nusamart.transaksi WHERE transaksi_id > 34986
UNION ALL
SELECT 'transaksi_item.baris_lama', COUNT(*)::TEXT
FROM nusamart.transaksi_item WHERE transaksi_item_id <= 100000
UNION ALL
SELECT 'transaksi_item.hash_lama',
       md5(string_agg(transaksi_item_id || '|' || kuantitas || '|' || subtotal,
                      ',' ORDER BY transaksi_item_id))
FROM nusamart.transaksi_item WHERE transaksi_item_id <= 100000
UNION ALL
SELECT 'transaksi_item.baris_batch', COUNT(*)::TEXT
FROM nusamart.transaksi_item WHERE transaksi_item_id > 100000
UNION ALL
SELECT 'transaksi_item.id_batch', MIN(transaksi_item_id) || '/' || MAX(transaksi_item_id)
FROM nusamart.transaksi_item WHERE transaksi_item_id > 100000;
```

Hasil (juga disimpan mentah di `bukti-sumber-tidak-berubah.txt`):

```text
         pemeriksaan          |              nilai
------------------------------+----------------------------------
 transaksi.id_min/id_max_lama | 1/34986
 transaksi.id_batch           | 1749501/2249550
 transaksi_item.id_batch      | 5000002/10000051
 transaksi_item.baris_batch   | 4050
 transaksi.baris_batch        | 4050
 transaksi.baris_lama         | 34986
 transaksi.hash_lama          | 047eec1fde7cbd7099c15151e6f288eb
 transaksi_item.baris_lama    | 100000
 transaksi_item.hash_lama     | 75d3a27feafe873b13f92fe0ff12a53d
```

Sebelum batch dimuat, jumlah baris sudah tercatat 34.986 dan 100.000 dengan maksimum tanggal `2025-12-30`. Sesudah seluruh praktikum, kedua jumlah dan hash lama tetap sama. Id batch tidak bertabrakan dengan id lama.

## 4. Berkas CSV mentah

```powershell
Get-FileHash `
  'data/raw/nusamart-batch-harian/nusamart_oltp/transaksi.csv', `
  'data/raw/nusamart-batch-harian/nusamart_oltp/transaksi_item.csv' `
  -Algorithm SHA256 | ForEach-Object { "$($_.Path)  $($_.Hash)" }
```

```text
...\nusamart_oltp\transaksi.csv      E3DFF1BB5413756B58123831C5FD51AE88DD6E3774E1D10DFECE86C308BB0D49
...\nusamart_oltp\transaksi_item.csv E33819E99DAE5BCA3EFCBA30574ACC38C2D2A9FC178EBD03B06E7E88780AD0BF
```

Git juga melaporkan tidak ada perubahan pada direktori tersebut:

```powershell
git status --short -- data/raw/nusamart-batch-harian
```

```text
(tanpa keluaran)
```

## 5. Apa yang memang berubah

| Objek | Perubahan | Sah? |
|---|---|---|
| `nusamart.transaksi`, `transaksi_item` | +4.050 baris baru per tabel | Ya, pre-lab `append` |
| `source.datasets.json` | Catatan `appended` ditambahkan | Ya, metadata loader |
| `staging.penjualan_gabungan` | +3.950 baris batch 3 | Ya, hasil pipeline |
| `gudang.fakta_penjualan` | +3.950 baris, lalu −333 baris terkarantina | Ya, hasil ETL + karantina |
| `gudang.karantina_penjualan` | Tabel baru berisi 101 transaksi | Ya, sesuai Modul 10 |
| `dbt_mart.*`, `dbt_staging.*` | Dibangun ulang oleh dbt | Ya, turunan gudang |

Tidak ada baris lama di sumber yang berubah nilai, dihapus, atau ditimpa.
