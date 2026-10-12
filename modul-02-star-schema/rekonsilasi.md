# Rekonsilasi
>by : Naufal Aziz Ferdian(124450116)

```sql
-- @source
-- Q1-sumber. Empat join, satu berjenjang ke tabel yang sama.
SELECT COALESCE(induk.nama_kategori, '(tanpa kategori)') AS kategori,
       TO_CHAR(t.waktu_transaksi, 'YYYYMM')::INTEGER     AS tahun_bulan,
       SUM(ti.subtotal)                  AS nilai_penjualan,
       SUM(ti.kuantitas)::NUMERIC(14,3)  AS unit_terjual
FROM       nusamart.transaksi_item ti
JOIN       nusamart.transaksi t     ON t.transaksi_id    = ti.transaksi_id
JOIN       nusamart.produk p        ON p.produk_id       = ti.produk_id
LEFT JOIN  nusamart.kategori k      ON k.kategori_id     = p.kategori_id
LEFT JOIN  nusamart.kategori induk  ON induk.kategori_id = k.induk_kategori_id
WHERE      t.status <> 'BATAL'
  AND      EXTRACT(YEAR FROM t.waktu_transaksi) = 2024
GROUP  BY 1, 2
ORDER  BY 1, 2;
```

     kategori     | tahun_bulan | nilai_penjualan | unit_terjual
------------------+-------------+-----------------+--------------
 (tanpa kategori) |      202401 |      7259043.40 |       44.000
 (tanpa kategori) |      202402 |      3410373.74 |       43.000
 (tanpa kategori) |      202403 |      3599067.24 |       37.000
 (tanpa kategori) |      202404 |      4022315.85 |       34.000
 (tanpa kategori) |      202405 |      7406242.19 |       44.000
 (tanpa kategori) |      202406 |      7131797.50 |       40.000
 (tanpa kategori) |      202407 |      6416893.42 |       33.000
 (tanpa kategori) |      202408 |      2667619.19 |       20.000
 (tanpa kategori) |      202409 |      7597003.06 |       37.000
 (tanpa kategori) |      202410 |      4467856.80 |       27.000
 (tanpa kategori) |      202411 |      6635348.43 |       37.000
 (tanpa kategori) |      202412 |      6867306.67 |       43.000
 Elektronik       |      202401 |    123400334.98 |      839.000
 Elektronik       |      202402 |    116407192.58 |      818.000
 Elektronik       |      202403 |    123644038.46 |      829.000
 Elektronik       |      202404 |    114364775.84 |      726.000
 Elektronik       |      202405 |    147050531.61 |      970.000
 Elektronik       |      202406 |    134778156.69 |      861.000
 Elektronik       |      202407 |    141443795.93 |      946.000
 Elektronik       |      202408 |    136012158.21 |      848.000
(20 dari 72 baris ditampilkan)
```
```


```sql
-- @source
-- Q2-sumber.
SELECT p.sku,
       p.nama_produk,
       COALESCE(induk.nama_kategori, '(tanpa kategori)') AS kategori,
       SUM(ti.subtotal)                 AS nilai_penjualan,
       SUM(ti.kuantitas)::NUMERIC(14,3) AS unit_terjual
FROM       nusamart.transaksi_item ti
JOIN       nusamart.transaksi t    ON t.transaksi_id    = ti.transaksi_id
JOIN       nusamart.toko tk        ON tk.toko_id        = t.toko_id
JOIN       nusamart.produk p       ON p.produk_id       = ti.produk_id
LEFT JOIN  nusamart.kategori k     ON k.kategori_id     = p.kategori_id
LEFT JOIN  nusamart.kategori induk ON induk.kategori_id = k.induk_kategori_id
WHERE      t.status <> 'BATAL'
  AND      tk.provinsi = 'Lampung'
GROUP  BY p.sku, p.nama_produk, induk.nama_kategori
ORDER  BY nilai_penjualan DESC
LIMIT  10
```
```
```


    sku     |          nama_produk           |    kategori    | nilai_penjualan | unit_terjual
------------+--------------------------------+----------------+-----------------+--------------
 SKU0102507 | Impedit Esse refill            | Rumah Tangga   |      3837432.48 |       12.000
 SKU0009932 | Accusamus Odio refill          | Rumah Tangga   |      3800013.84 |       12.000
 SKU0025867 | Quae Dolorum 1kg               | Elektronik     |      3778446.48 |       12.000
 SKU0016654 | Facere Harum 1kg               | Rumah Tangga   |      3762208.08 |       12.000
 SKU0143260 | Quam Eum isi 12                | Makanan        |      3757491.24 |       12.000
 SKU0050810 | Est Impedit isi 12             | Perawatan Diri |      3754476.60 |       12.000
 SKU0053456 | Corrupti Iusto refill          | Minuman        |      3751766.76 |       12.000
 SKU0147317 | Exercitationem Quibusdam 500ml | Makanan        |      3748943.04 |       12.000
 SKU0004528 | Ducimus Hic 1kg                | Makanan        |      3743590.44 |       12.000
 SKU0119028 | Expedita Eaque 1kg             | Minuman        |      3736800.36 |       12.000
(10 baris)

```sql
-- @source
-- Q3-sumber. EXTRACT(ISODOW) IN (6, 7) harus sepadan dengan dim_tanggal.akhir_pekan.
SELECT tk.tipe_toko,
       CASE WHEN EXTRACT(ISODOW FROM t.waktu_transaksi) IN (6, 7)
            THEN 'Akhir pekan' ELSE 'Hari kerja' END AS jenis_hari,
       COUNT(DISTINCT (t.toko_id, t.nomor_struk))    AS jumlah_struk,
       SUM(ti.subtotal)                              AS nilai_penjualan,
       ROUND(SUM(ti.subtotal)
             / COUNT(DISTINCT (t.toko_id, t.nomor_struk)), 2) AS nilai_per_struk
FROM   nusamart.transaksi_item ti
JOIN   nusamart.transaksi t ON t.transaksi_id = ti.transaksi_id
JOIN   nusamart.toko tk     ON tk.toko_id     = t.toko_id
WHERE  t.status <> 'BATAL'
GROUP  BY 1, 2
ORDER  BY 1, 2;
```
```
```
  tipe_toko  |  jenis_hari | jumlah_struk | nilai_penjualan | nilai_per_struk
-------------+-------------+--------------+-----------------+-----------------
 Grosir      | Akhir pekan |         2494 |   2192382456.15 |       879062.73
 Grosir      | Hari kerja  |         6254 |   5571684755.66 |       890899.39
 Hypermarket | Akhir pekan |         2509 |   2249581849.61 |       896604.96
 Hypermarket | Hari kerja  |         6377 |   5772734136.63 |       905242.93
 Minimarket  | Akhir pekan |         2088 |   1838064475.36 |       880299.08
 Minimarket  | Hari kerja  |         5042 |   4624126731.58 |       917121.53
 Supermarket | Akhir pekan |         2729 |   2500953816.44 |       916435.99
 Supermarket | Hari kerja  |         6763 |   5997703103.26 |       886840.62
(8 baris)


```sql
-- @dw
WITH gudang AS (
  SELECT COALESCE(dp.kategori, '(tanpa kategori)') AS kategori, dt.tahun_bulan,
         SUM(f.subtotal) AS nilai, SUM(f.kuantitas)::NUMERIC(14,3) AS unit
  FROM   fakta_penjualan f
  JOIN   dim_produk  dp ON dp.produk_key  = f.produk_key
  JOIN   dim_tanggal dt ON dt.tanggal_key = f.tanggal_key
  WHERE  dt.tahun = 2024
  GROUP  BY 1, 2
), sumber AS (
  SELECT COALESCE(induk.nama_kategori, '(tanpa kategori)'),
         TO_CHAR(t.waktu_transaksi, 'YYYYMM')::INTEGER,
         SUM(ti.subtotal), SUM(ti.kuantitas)::NUMERIC(14,3)
  FROM       src_oltp.transaksi_item ti
  JOIN       src_oltp.transaksi t    ON t.transaksi_id    = ti.transaksi_id
  JOIN       src_oltp.produk p       ON p.produk_id       = ti.produk_id
  LEFT JOIN  src_oltp.kategori k     ON k.kategori_id     = p.kategori_id
  LEFT JOIN  src_oltp.kategori induk ON induk.kategori_id = k.induk_kategori_id
  WHERE  t.status <> 'BATAL'
    AND  t.waktu_transaksi >= DATE '2024-01-01'
    AND  t.waktu_transaksi <  DATE '2025-01-01'
  GROUP  BY 1, 2
)
SELECT (SELECT COUNT(*) FROM gudang) AS baris_gudang,
       (SELECT COUNT(*) FROM sumber) AS baris_sumber,
       (SELECT COUNT(*) FROM (SELECT * FROM gudang EXCEPT SELECT * FROM sumber) x) AS hanya_di_gudang,
       (SELECT COUNT(*) FROM (SELECT * FROM sumber EXCEPT SELECT * FROM gudang) x) AS hanya_di_sumber;
```
```
```

 baris_gudang | baris_sumber | hanya_di_gudang | hanya_di_sumber
--------------+--------------+-----------------+-----------------
           72 |           72 |               0 |               0
(1 baris)
