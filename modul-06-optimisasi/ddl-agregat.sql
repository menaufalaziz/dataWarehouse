-- Modul 06 -- Membuat aggregate table, materialized view, dan skrip penyegaran.

-- 1. Aggregate table
CREATE TABLE mart.agg_penjualan_bulanan (
  tahun_bulan     INTEGER       NOT NULL,
  kategori        VARCHAR(60)   NOT NULL,
  provinsi        VARCHAR(60)   NOT NULL,
  unit_terjual    NUMERIC(14,2) NOT NULL,
  nilai_penjualan NUMERIC(16,2) NOT NULL,
  PRIMARY KEY (tahun_bulan, kategori, provinsi)
);

INSERT INTO mart.agg_penjualan_bulanan
SELECT dt.tahun_bulan, COALESCE(dp.kategori, '(tanpa kategori)'), dtk.provinsi,
       SUM(f.kuantitas), SUM(f.subtotal)
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_tanggal dt ON dt.tanggal_key = f.tanggal_key
JOIN   gudang.dim_produk  dp ON dp.produk_key  = f.produk_key
JOIN   gudang.dim_toko   dtk ON dtk.toko_key   = f.toko_key
GROUP  BY 1, 2, 3;

-- 2. Materialized view
CREATE MATERIALIZED VIEW mart.mv_penjualan_bulanan AS
SELECT dt.tahun_bulan, COALESCE(dp.kategori, '(tanpa kategori)') AS kategori, dtk.provinsi,
       SUM(f.kuantitas) AS unit_terjual,
       SUM(f.subtotal)  AS nilai_penjualan
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_tanggal dt ON dt.tanggal_key = f.tanggal_key
JOIN   gudang.dim_produk  dp ON dp.produk_key  = f.produk_key
JOIN   gudang.dim_toko   dtk ON dtk.toko_key   = f.toko_key
GROUP  BY 1, 2, 3;

CREATE UNIQUE INDEX ux_mv_penjualan_bulanan
  ON mart.mv_penjualan_bulanan (tahun_bulan, kategori, provinsi);

-- 3. Skrip penyegaran sebagian (satu bulan, contoh: Juni 2024)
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

-- 4. Skrip penyegaran penuh materialized view
REFRESH MATERIALIZED VIEW mart.mv_penjualan_bulanan;