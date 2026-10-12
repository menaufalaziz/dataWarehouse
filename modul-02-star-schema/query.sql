-- @dw
-- Q1. Nilai penjualan per kategori produk per bulan sepanjang 2024.
SELECT COALESCE(dp.kategori, '(tanpa kategori)') AS kategori,
       dt.tahun_bulan,
       SUM(f.subtotal)                 AS nilai_penjualan,
       SUM(f.kuantitas)::NUMERIC(14,3) AS unit_terjual
FROM   fakta_penjualan f
JOIN   dim_produk  dp ON dp.produk_key  = f.produk_key
JOIN   dim_tanggal dt ON dt.tanggal_key = f.tanggal_key
WHERE  dt.tahun = 2024
GROUP  BY COALESCE(dp.kategori, '(tanpa kategori)'), dt.tahun_bulan
ORDER  BY kategori, dt.tahun_bulan;

-- @dw
-- Q2. Sepuluh produk bernilai penjualan tertinggi di Lampung.
SELECT dp.sku,
       dp.nama_produk,
       COALESCE(dp.kategori, '(tanpa kategori)') AS kategori,
       SUM(f.subtotal)                 AS nilai_penjualan,
       SUM(f.kuantitas)::NUMERIC(14,3) AS unit_terjual
FROM   fakta_penjualan f
JOIN   dim_produk dp  ON dp.produk_key = f.produk_key
JOIN   dim_toko   dtk ON dtk.toko_key  = f.toko_key
WHERE  dtk.provinsi = 'Lampung'
GROUP  BY dp.sku, dp.nama_produk, dp.kategori
ORDER  BY nilai_penjualan DESC
LIMIT  10;

-- @dw
-- Q3. Hari kerja lawan akhir pekan per tipe toko.
SELECT dtk.tipe_toko,
       CASE WHEN dt.akhir_pekan THEN 'Akhir pekan' ELSE 'Hari kerja' END AS jenis_hari,
       COUNT(DISTINCT (f.toko_key, f.nomor_struk)) AS jumlah_struk,
       SUM(f.subtotal)                             AS nilai_penjualan,
       ROUND(SUM(f.subtotal)
             / COUNT(DISTINCT (f.toko_key, f.nomor_struk)), 2) AS nilai_per_struk
FROM   fakta_penjualan f
JOIN   dim_toko    dtk ON dtk.toko_key   = f.toko_key
JOIN   dim_tanggal dt  ON dt.tanggal_key = f.tanggal_key
GROUP  BY dtk.tipe_toko, dt.akhir_pekan
ORDER  BY dtk.tipe_toko, jenis_hari;
