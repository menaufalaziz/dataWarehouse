-- Modul 05 -- query uji Bagian D: penjualan Lampung, Januari-Juni 2024.
EXPLAIN (ANALYZE, BUFFERS)
SELECT dtk.provinsi, dt.tahun_bulan, SUM(f.subtotal)
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_toko    dtk ON dtk.toko_key   = f.toko_key
JOIN   gudang.dim_tanggal dt  ON dt.tanggal_key = f.tanggal_key
WHERE  dtk.provinsi = 'Lampung'
  AND  dt.tanggal BETWEEN DATE '2024-01-01' AND DATE '2024-06-30'
GROUP  BY 1, 2;
