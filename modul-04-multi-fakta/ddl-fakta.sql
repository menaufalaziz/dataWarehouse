
CREATE TABLE fakta_persediaan_harian (
  tanggal_key  INTEGER NOT NULL REFERENCES dim_tanggal(tanggal_key),
  produk_key   INTEGER NOT NULL REFERENCES dim_produk(produk_key),
  toko_key     INTEGER NOT NULL REFERENCES dim_toko(toko_key),
  saldo_awal   NUMERIC(12,2) NOT NULL,   -- semi-aditif
  masuk        NUMERIC(12,2) NOT NULL,   -- aditif
  keluar       NUMERIC(12,2) NOT NULL,   -- aditif
  saldo_akhir  NUMERIC(12,2) NOT NULL,   -- semi-aditif
  PRIMARY KEY (tanggal_key, produk_key, toko_key)
);