```
-- @dw
WITH j AS (
  SELECT dt.tahun_bulan, dp.kategori, dtk.provinsi, f.kuantitas
  FROM   fakta_penjualan f
  JOIN   dim_tanggal dt  ON dt.tanggal_key = f.tanggal_key
  JOIN   dim_produk  dp  ON dp.produk_key  = f.produk_key
  JOIN   dim_toko    dtk ON dtk.toko_key   = f.toko_key
  WHERE  dt.tahun_bulan = 202401 AND dp.kategori = 'Makanan'
    AND  dtk.provinsi = 'Sumatera Selatan'
), p AS (
  SELECT dt.tahun_bulan, dp.kategori, dtk.provinsi, s.saldo_akhir
  FROM   fakta_persediaan_harian s
  JOIN   dim_tanggal dt  ON dt.tanggal_key = s.tanggal_key
  JOIN   dim_produk  dp  ON dp.produk_key  = s.produk_key
  JOIN   dim_toko    dtk ON dtk.toko_key   = s.toko_key
  WHERE  dt.tahun_bulan = 202401 AND dp.kategori = 'Makanan'
    AND  dtk.provinsi = 'Sumatera Selatan'
)
SELECT (SELECT COUNT(*) FROM j)          AS baris_penjualan,
       (SELECT COUNT(*) FROM p)          AS baris_persediaan,
       (SELECT SUM(kuantitas) FROM j)    AS unit_benar,
       (SELECT SUM(saldo_akhir) FROM p)  AS saldo_benar,
       COUNT(*)                          AS baris_hasil_join,
       SUM(j.kuantitas)                  AS unit_setelah_join,
       SUM(p.saldo_akhir)                AS saldo_setelah_join
FROM   j JOIN p USING (tahun_bulan, kategori, provinsi);
```



Hasil dari Query-nya:

| 1 | | | | | | |
|:---|:---|:---|:---|:---|:---|:---|
| 176 | 4216 | 344.00 | 611899.00 | 742016 | 1450304.00 | 107694224.00 |
| | | | | | | |
