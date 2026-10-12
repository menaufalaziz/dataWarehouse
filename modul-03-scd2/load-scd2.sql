-- @berkas modul-03-scd2/load-scd2.sql
-- Pemuatan SCD-2 dim_produk, satu batch sekali:
--   psql -X -q -p 5434 -d nusamart_dw -v ON_ERROR_STOP=1 -v batch=1 -f modul-03-scd2/load-scd2.sql


BEGIN;

-- Langkah 1: tutup versi kini yang atribut Type 2-nya berubah.
UPDATE dim_produk d
SET    selesai_berlaku = p.berlaku_sejak,
       baris_kini      = FALSE
FROM   staging_produk_perubahan p
WHERE  d.produk_id  = p.produk_id
  AND  p.batch      = :batch
  AND  d.baris_kini
  AND  (d.harga_jual   IS DISTINCT FROM p.harga_jual
     OR d.kategori     IS DISTINCT FROM p.kategori
     OR d.sub_kategori IS DISTINCT FROM p.sub_kategori
     OR d.merek        IS DISTINCT FROM p.merek);

-- Langkah 2: buka versi baru mulai tanggal perubahan, hanya bila
-- Langkah 1 benar-benar menutup versi kini.
INSERT INTO dim_produk (produk_id, sku, nama_produk, merek, kategori,
                        sub_kategori, satuan, berat_gram, harga_jual,
                        mulai_berlaku, selesai_berlaku, baris_kini, versi)
SELECT p.produk_id, p.sku, p.nama_produk, p.merek, p.kategori,
       p.sub_kategori, p.satuan, p.berat_gram, p.harga_jual,
       p.berlaku_sejak, DATE '9999-12-31', TRUE,
       COALESCE((SELECT MAX(versi) FROM dim_produk d2
                 WHERE d2.produk_id = p.produk_id), 0) + 1
FROM   staging_produk_perubahan p
WHERE  p.batch = :batch
  AND  NOT EXISTS (SELECT 1 FROM dim_produk d
                   WHERE d.produk_id = p.produk_id AND d.baris_kini);

COMMIT;

SELECT versi, harga_jual, kategori, mulai_berlaku, selesai_berlaku, baris_kini
FROM   dim_produk
WHERE  produk_id IN (SELECT produk_id FROM staging_produk_perubahan)
ORDER  BY mulai_berlaku;
