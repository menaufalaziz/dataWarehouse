-- @dw
-- Grain: satu baris mewakili satu produk pada satu baris struk penjualan
--        di satu toko pada satu waktu.
DROP TABLE IF EXISTS fakta_penjualan;

CREATE TABLE fakta_penjualan (
  tanggal_key INTEGER NOT NULL REFERENCES dim_tanggal (tanggal_key),
  produk_key INTEGER NOT NULL REFERENCES dim_produk (produk_key),
  toko_key INTEGER NOT NULL REFERENCES dim_toko (toko_key),
  nomor_struk VARCHAR(25) NOT NULL, -- degenerate dimension
  transaksi_id BIGINT NOT NULL, -- penelusuran balik ke sumber
  kuantitas NUMERIC(10, 2) NOT NULL,
  harga_satuan NUMERIC(12, 2) NOT NULL, -- non-additive
  diskon NUMERIC(12, 2) NOT NULL DEFAULT 0,
  subtotal NUMERIC(14, 2) NOT NULL
);

COMMENT ON TABLE fakta_penjualan IS 'Grain: satu produk pada satu baris struk penjualan di satu toko pada satu waktu.';

COMMENT ON COLUMN fakta_penjualan.harga_satuan IS 'Measure non-aditif: disimpan untuk harga rata-rata tertimbang, jangan dijumlahkan.';

-- @dw
DROP TABLE IF EXISTS dim_produk CASCADE;

DROP TABLE IF EXISTS dim_toko CASCADE;

CREATE TABLE dim_produk (
  produk_key INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  produk_id INTEGER NOT NULL UNIQUE, -- natural key dari sumber
  sku VARCHAR(20) NOT NULL,
  nama_produk VARCHAR(150) NOT NULL,
  merek VARCHAR(60),
  kategori VARCHAR(60), -- hierarki yang diratakan
  sub_kategori VARCHAR(60),
  satuan VARCHAR(15),
  berat_gram NUMERIC(10, 2)
);

COMMENT ON TABLE dim_produk IS 'Satu baris mewakili satu produk. Keadaan terkini saja; histori dibangun pada Modul 3.';

COMMENT ON COLUMN dim_produk.kategori IS 'Kategori induk hasil perataan hierarki. NULL bila induknya tidak ada di sumber.';

COMMENT ON COLUMN dim_produk.sub_kategori IS 'Kategori langsung produk. NULL bila produk belum dikategorikan.';

CREATE TABLE dim_toko (
  toko_key INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  toko_id INTEGER NOT NULL UNIQUE,
  kode_toko VARCHAR(15) NOT NULL,
  nama_toko VARCHAR(100) NOT NULL,
  kota VARCHAR(60),
  provinsi VARCHAR(60),
  tipe_toko VARCHAR(30),
  tanggal_buka DATE
);

COMMENT ON TABLE dim_toko IS 'Satu baris mewakili satu gerai. Diambil apa adanya dari sumber.';

-- @dw
INSERT INTO
  dim_toko (
    toko_id,
    kode_toko,
    nama_toko,
    kota,
    provinsi,
    tipe_toko,
    tanggal_buka
  )
SELECT
  toko_id,
  kode_toko,
  nama_toko,
  kota,
  provinsi,
  tipe_toko,
  tanggal_buka
FROM
  staging_toko;

INSERT INTO
  dim_produk (
    produk_id,
    sku,
    nama_produk,
    merek,
    kategori,
    sub_kategori,
    satuan,
    berat_gram
  )
SELECT
  p.produk_id,
  p.sku,
  p.nama_produk,
  p.merek,
  induk.nama_kategori AS kategori,
  k.nama_kategori AS sub_kategori,
  p.satuan,
  p.berat_gram
FROM
  staging_produk p
  LEFT JOIN staging_kategori k ON k.kategori_id = p.kategori_id
  LEFT JOIN staging_kategori induk ON induk.kategori_id = k.induk_kategori_id;
