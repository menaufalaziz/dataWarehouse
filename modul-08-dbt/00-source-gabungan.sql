-- =============================================================================
-- Modul 08 -- Tiga source dbt yang belum dibentuk pipeline Modul 7
-- Dijalankan pada: nusamart_dw (port 5434), dari Terminal mata kuliah:
--   psql -X -q -p 5434 -d nusamart_dw -f modul-08-dbt/00-source-gabungan.sql
--
-- Pipeline Modul 7 mengisi staging.penjualan_gabungan. Tiga source lainnya
-- disediakan sebagai view di schema staging:
--   produk_gabungan  seluruh versi produk tiga sumber. Riwayat SCD-2 hanya
--                    ada di gudang.dim_produk, sehingga view membacanya dari
--                    sana dan mengembalikan kode kategori induknya.
--   toko_gabungan    toko; kedua sumber tambahan memakai toko_id sistem oltp.
--   audit_muat       catatan jalannya pipeline Modul 7.
-- =============================================================================
\set ON_ERROR_STOP on

CREATE OR REPLACE VIEW staging.produk_gabungan AS
SELECT p.produk_id, p.sku, p.nama_produk, p.merek,
       k.kode_kategori, p.berat_gram,
       p.mulai_berlaku, p.selesai_berlaku, p.baris_kini,
       p.sumber_asal AS sumber
FROM   gudang.dim_produk p
LEFT JOIN staging.staging_kategori k
       ON  k.nama_kategori = p.kategori
       AND k.induk_kategori_id IS NULL
WHERE  p.produk_key <> -1;

CREATE OR REPLACE VIEW staging.toko_gabungan AS
SELECT toko_id, kode_toko, nama_toko, kota, provinsi, tipe_toko,
       'oltp'::VARCHAR(10) AS sumber
FROM   staging.staging_toko;

CREATE OR REPLACE VIEW staging.audit_muat AS
SELECT * FROM gudang.audit_muat;

SELECT 'penjualan_gabungan' AS source, COUNT(*) AS baris
FROM   staging.penjualan_gabungan
UNION ALL SELECT 'produk_gabungan', COUNT(*) FROM staging.produk_gabungan
UNION ALL SELECT 'toko_gabungan',   COUNT(*) FROM staging.toko_gabungan
UNION ALL SELECT 'audit_muat',      COUNT(*) FROM staging.audit_muat;
