-- Dataset dashboard NusaMart. Setiap query menulis satu berkas CSV lewat
-- COPY ... TO STDOUT \g berkas, sehingga notebook tidak perlu membuka koneksi
-- ke basis data. Dijalankan dari Terminal mata kuliah, di akar mata kuliah:
--   psql -X -p 5434 -d nusamart_dw -f modul-09-olap/dataset-dashboard.sql
\set ON_ERROR_STOP on

-- Chart 1 dan 2: penjualan per bulan, kategori, dan provinsi.
COPY (
  SELECT tahun, tahun_bulan, COALESCE(kategori, '(tanpa kategori)') AS kategori,
         provinsi, unit_terjual, nilai_penjualan
  FROM   mart.v_penjualan_bulanan
  ORDER  BY tahun_bulan, kategori, provinsi
) TO STDOUT (FORMAT csv, HEADER)
\g modul-09-olap/ds-penjualan-bulanan.csv

-- Chart 3: sepuluh produk teratas per tahun, per provinsi dan nasional.
-- GROUPING SETS menghitung kedua tingkat dalam satu pembacaan fakta.
COPY (
  WITH nilai AS (
    SELECT dt.tahun,
           CASE WHEN GROUPING(dtk.provinsi) = 1 THEN 'SELURUH INDONESIA'
                ELSE COALESCE(dtk.provinsi, 'Tidak Diketahui') END AS wilayah,
           dp.nama_produk,
           SUM(f.subtotal) AS nilai_penjualan
    FROM   gudang.fakta_penjualan f
    JOIN   gudang.dim_tanggal dt  ON dt.tanggal_key = f.tanggal_key
    JOIN   gudang.dim_produk  dp  ON dp.produk_key  = f.produk_key
    JOIN   gudang.dim_toko    dtk ON dtk.toko_key   = f.toko_key
    GROUP  BY GROUPING SETS ((dt.tahun, dtk.provinsi, dp.nama_produk),
                             (dt.tahun, dp.nama_produk))
  )
  SELECT tahun, wilayah, peringkat, nama_produk, nilai_penjualan
  FROM  (SELECT n.*, ROW_NUMBER() OVER (PARTITION BY tahun, wilayah
                                        ORDER BY nilai_penjualan DESC,
                                                 nama_produk) AS peringkat
         FROM   nilai n) r
  WHERE  peringkat <= 10
  ORDER  BY tahun, wilayah, peringkat
) TO STDOUT (FORMAT csv, HEADER)
\g modul-09-olap/ds-produk-teratas.csv

-- Chart 4: drill-across penjualan dan persediaan.
COPY (
  SELECT tahun_bulan, kategori, provinsi, unit_terjual, nilai_penjualan,
         rata_saldo, perputaran
  FROM   mart.v_penjualan_lawan_persediaan
  ORDER  BY tahun_bulan, kategori, provinsi
) TO STDOUT (FORMAT csv, HEADER)
\g modul-09-olap/ds-penjualan-persediaan.csv
