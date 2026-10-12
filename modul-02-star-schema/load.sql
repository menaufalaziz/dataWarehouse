-- @dw
INSERT INTO fakta_penjualan (
  tanggal_key, produk_key, toko_key, nomor_struk, transaksi_id,
  kuantitas, harga_satuan, diskon, subtotal)
SELECT dt.tanggal_key,
       dp.produk_key,
       dtk.toko_key,
       s.nomor_struk,
       s.transaksi_id,
       s.kuantitas,
       s.harga_satuan,
       s.diskon,
       s.subtotal
FROM   staging_penjualan s
JOIN   dim_tanggal dt  ON dt.tanggal   = s.waktu_transaksi::DATE
JOIN   dim_produk  dp  ON dp.produk_id = s.produk_id
JOIN   dim_toko    dtk ON dtk.toko_id  = s.toko_id
WHERE  s.status <> 'BATAL';

-- @dw
INSERT INTO dim_toko (toko_id, kode_toko, nama_toko, kota, provinsi,
                      tipe_toko, tanggal_buka)
SELECT toko_id, kode_toko, nama_toko, kota, provinsi, tipe_toko, tanggal_buka
FROM   staging_toko;

INSERT INTO dim_produk (produk_id, sku, nama_produk, merek,
                        kategori, sub_kategori, satuan, berat_gram)
SELECT     p.produk_id, p.sku, p.nama_produk, p.merek,
           induk.nama_kategori AS kategori,
           k.nama_kategori     AS sub_kategori,
           p.satuan, p.berat_gram
FROM       staging_produk p
LEFT JOIN  staging_kategori k     ON k.kategori_id     = p.kategori_id
LEFT JOIN  staging_kategori induk ON induk.kategori_id = k.induk_kategori_id;
