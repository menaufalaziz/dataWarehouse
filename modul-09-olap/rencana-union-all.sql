EXPLAIN (ANALYZE, BUFFERS)
SELECT dp.kategori, dt.tahun_bulan, SUM(f.subtotal)
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_produk  dp ON dp.produk_key  = f.produk_key
JOIN   gudang.dim_tanggal dt ON dt.tanggal_key = f.tanggal_key
GROUP  BY dp.kategori, dt.tahun_bulan
UNION ALL
SELECT dp.kategori, NULL, SUM(f.subtotal)
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_produk  dp ON dp.produk_key  = f.produk_key
GROUP  BY dp.kategori
UNION ALL
SELECT NULL, NULL, SUM(f.subtotal)
FROM   gudang.fakta_penjualan f;
