-- Modul 06 -- Membangun ulang fakta_penjualan menjadi tabel berpartisi bulanan.
-- Dijalankan setelah 00-gudang-sedang.sql selesai.

DROP TABLE IF EXISTS gudang.fakta_penjualan_p CASCADE;

CREATE TABLE gudang.fakta_penjualan_p (
  LIKE gudang.fakta_penjualan INCLUDING DEFAULTS
) PARTITION BY RANGE (tanggal_key);

DO $$
DECLARE
  bulan   DATE;
  mulai   DATE := DATE '2020-01-01';
  selesai DATE := DATE '2027-01-01';
  nama    TEXT;
BEGIN
  bulan := mulai;
  WHILE bulan < selesai LOOP
    nama := format('fakta_penjualan_%s', to_char(bulan, 'YYYY_MM'));
    EXECUTE format(
      'CREATE TABLE gudang.%I PARTITION OF gudang.fakta_penjualan_p
         FOR VALUES FROM (%s) TO (%s)',
      nama,
      to_char(bulan, 'YYYYMMDD'),
      to_char(bulan + INTERVAL '1 month', 'YYYYMMDD'));
    bulan := bulan + INTERVAL '1 month';
  END LOOP;
END $$;

CREATE TABLE gudang.fakta_penjualan_lain
  PARTITION OF gudang.fakta_penjualan_p DEFAULT;

INSERT INTO gudang.fakta_penjualan_p
SELECT * FROM gudang.fakta_penjualan;

ALTER TABLE gudang.fakta_penjualan   RENAME TO fakta_penjualan_lama;
ALTER TABLE gudang.fakta_penjualan_p RENAME TO fakta_penjualan;

CREATE OR REPLACE VIEW mart.v_penjualan_bulanan AS
SELECT dt.tahun, dt.tahun_bulan, dp.kategori, dtk.provinsi,
       SUM(f.kuantitas) AS unit_terjual,
       SUM(f.subtotal)  AS nilai_penjualan
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_tanggal dt  ON dt.tanggal_key = f.tanggal_key
JOIN   gudang.dim_produk  dp  ON dp.produk_key  = f.produk_key
JOIN   gudang.dim_toko    dtk ON dtk.toko_key   = f.toko_key
GROUP  BY 1, 2, 3, 4;

ALTER TABLE gudang.fakta_penjualan
  ADD CONSTRAINT fk_fp_tanggal FOREIGN KEY (tanggal_key)
      REFERENCES gudang.dim_tanggal(tanggal_key),
  ADD CONSTRAINT fk_fp_produk  FOREIGN KEY (produk_key)
      REFERENCES gudang.dim_produk(produk_key),
  ADD CONSTRAINT fk_fp_toko    FOREIGN KEY (toko_key)
      REFERENCES gudang.dim_toko(toko_key),
  ADD CONSTRAINT fk_fp_flag    FOREIGN KEY (flag_key)
      REFERENCES gudang.dim_transaksi_flag(flag_key);

ANALYZE gudang.fakta_penjualan;