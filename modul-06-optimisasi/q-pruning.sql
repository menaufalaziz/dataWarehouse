-- Modul 06 -- query uji yang sama, ditambah predikat atas kunci partisi.
EXPLAIN (ANALYZE, BUFFERS)
SELECT dp.kategori, dt.tahun_bulan, SUM(f.subtotal) AS nilai_penjualan
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_tanggal dt  ON dt.tanggal_key = f.tanggal_key
JOIN   gudang.dim_produk  dp  ON dp.produk_key  = f.produk_key
JOIN   gudang.dim_toko    dtk ON dtk.toko_key   = f.toko_key
WHERE  dtk.provinsi = 'Lampung'
  AND  f.tanggal_key BETWEEN 20240101 AND 20240630   -- kunci partisi
  AND  dt.tanggal BETWEEN DATE '2024-01-01' AND DATE '2024-06-30'
GROUP  BY 1, 2;
