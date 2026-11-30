EXPLAIN (ANALYZE, BUFFERS)
SELECT dp.kategori, dt.tahun_bulan, SUM(f.subtotal)
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_produk  dp ON dp.produk_key  = f.produk_key
JOIN   gudang.dim_tanggal dt ON dt.tanggal_key = f.tanggal_key
GROUP  BY GROUPING SETS ((dp.kategori, dt.tahun_bulan), (dp.kategori), ());
