-- Modul 05 -- tabel fakta penjualan dengan tipe fisik yang diperbaiki.
-- Uang disimpan dalam sen sebagai bilangan bulat; kolom berlebar tetap
-- diurutkan dari alignment terbesar, kolom berukuran berubah paling akhir.
SET client_min_messages = warning;
DROP TABLE IF EXISTS gudang.fakta_penjualan_baru;

CREATE TABLE gudang.fakta_penjualan_baru (
  transaksi_id      BIGINT      NOT NULL,
  subtotal_sen      BIGINT      NOT NULL,
  tanggal_key       INTEGER     NOT NULL REFERENCES gudang.dim_tanggal (tanggal_key),
  produk_key        INTEGER     NOT NULL REFERENCES gudang.dim_produk (produk_key),
  toko_key          INTEGER     NOT NULL REFERENCES gudang.dim_toko (toko_key),
  flag_key          INTEGER     NOT NULL REFERENCES gudang.dim_transaksi_flag (flag_key),
  harga_satuan_sen  INTEGER     NOT NULL,
  diskon_sen        INTEGER     NOT NULL DEFAULT 0,
  kuantitas         SMALLINT    NOT NULL,
  nomor_struk       VARCHAR(25) NOT NULL
);

COMMENT ON COLUMN gudang.fakta_penjualan_baru.subtotal_sen     IS 'Subtotal baris dalam sen (rupiah x 100).';
COMMENT ON COLUMN gudang.fakta_penjualan_baru.harga_satuan_sen IS 'Harga satuan dalam sen; non-additive.';
COMMENT ON COLUMN gudang.fakta_penjualan_baru.diskon_sen       IS 'Diskon baris dalam sen.';

INSERT INTO gudang.fakta_penjualan_baru
SELECT transaksi_id, ROUND(subtotal * 100)::BIGINT,
       tanggal_key, produk_key, toko_key, flag_key,
       ROUND(harga_satuan * 100)::INTEGER, ROUND(diskon * 100)::INTEGER,
       kuantitas::SMALLINT, nomor_struk
FROM   gudang.fakta_penjualan;

-- Tidak ada angka yang berubah: setiap total sama persis sampai ke sen.
SELECT (SELECT COUNT(*) FROM gudang.fakta_penjualan_baru)
       - (SELECT COUNT(*) FROM gudang.fakta_penjualan)                    AS selisih_baris,
       (SELECT SUM(subtotal_sen) FROM gudang.fakta_penjualan_baru)
       - (SELECT SUM(subtotal) * 100 FROM gudang.fakta_penjualan)::BIGINT AS selisih_subtotal_sen,
       (SELECT SUM(harga_satuan_sen) FROM gudang.fakta_penjualan_baru)
       - (SELECT SUM(harga_satuan) * 100 FROM gudang.fakta_penjualan)::BIGINT AS selisih_harga_sen,
       (SELECT SUM(diskon_sen) FROM gudang.fakta_penjualan_baru)
       - (SELECT SUM(diskon) * 100 FROM gudang.fakta_penjualan)::BIGINT   AS selisih_diskon_sen;

-- Lebar baris dan heap, lama lawan baru.
SELECT 'lama' AS rancangan,
       ROUND(AVG(pg_column_size(f.*)), 2) AS byte_per_baris,
       pg_relation_size('gudang.fakta_penjualan') / 8192 AS page,
       pg_size_pretty(pg_relation_size('gudang.fakta_penjualan')) AS heap
FROM   gudang.fakta_penjualan f
UNION ALL
SELECT 'baru',
       ROUND(AVG(pg_column_size(f.*)), 2),
       pg_relation_size('gudang.fakta_penjualan_baru') / 8192,
       pg_size_pretty(pg_relation_size('gudang.fakta_penjualan_baru'))
FROM   gudang.fakta_penjualan_baru f
ORDER  BY rancangan DESC;
