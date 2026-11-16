-- Modul 06 -- waktu penyegaran sebagian (agregat) lawan penuh (materialized view).
\timing on
BEGIN;
DELETE FROM mart.agg_penjualan_bulanan WHERE tahun_bulan = 202406;
INSERT INTO mart.agg_penjualan_bulanan
SELECT dt.tahun_bulan, COALESCE(dp.kategori, '(tanpa kategori)'), dtk.provinsi,
       SUM(f.kuantitas), SUM(f.subtotal)
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_tanggal dt ON dt.tanggal_key = f.tanggal_key
JOIN   gudang.dim_produk  dp ON dp.produk_key  = f.produk_key
JOIN   gudang.dim_toko   dtk ON dtk.toko_key   = f.toko_key
WHERE  f.tanggal_key BETWEEN 20240601 AND 20240630
GROUP  BY 1, 2, 3;
COMMIT;
REFRESH MATERIALIZED VIEW mart.mv_penjualan_bulanan;
\timing off
