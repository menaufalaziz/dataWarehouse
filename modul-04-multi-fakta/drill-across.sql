-- @dw
WITH penjualan AS (
  SELECT dt.tahun_bulan, dp.kategori, dtk.provinsi,
         SUM(f.kuantitas) AS unit_terjual,
         SUM(f.subtotal)  AS nilai_penjualan
  FROM   fakta_penjualan f
  JOIN   dim_tanggal dt  ON dt.tanggal_key = f.tanggal_key
  JOIN   dim_produk  dp  ON dp.produk_key  = f.produk_key
  JOIN   dim_toko    dtk ON dtk.toko_key   = f.toko_key
  GROUP  BY 1, 2, 3
),
persediaan AS (
  SELECT dt.tahun_bulan, dp.kategori, dtk.provinsi,
         ROUND(AVG(p.saldo_akhir), 2) AS rata_saldo   -- AVG, bukan SUM
  FROM   fakta_persediaan_harian p
  JOIN   dim_tanggal dt  ON dt.tanggal_key = p.tanggal_key
  JOIN   dim_produk  dp  ON dp.produk_key  = p.produk_key
  JOIN   dim_toko    dtk ON dtk.toko_key   = p.toko_key
  GROUP  BY 1, 2, 3
)
SELECT COALESCE(j.tahun_bulan, s.tahun_bulan) AS tahun_bulan,
       COALESCE(j.kategori,    s.kategori)    AS kategori,
       COALESCE(j.provinsi,    s.provinsi)    AS provinsi,
       j.unit_terjual,
       s.rata_saldo,
       ROUND(j.unit_terjual / NULLIF(s.rata_saldo, 0), 2) AS perputaran
FROM       penjualan  j
FULL OUTER JOIN persediaan s
       ON  s.tahun_bulan = j.tahun_bulan
       AND s.kategori IS NOT DISTINCT FROM j.kategori
       AND s.provinsi    = j.provinsi
ORDER  BY perputaran DESC NULLS LAST, tahun_bulan, kategori, provinsi;