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