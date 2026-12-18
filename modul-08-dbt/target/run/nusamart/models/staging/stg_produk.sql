
  create view "nusamart_dw"."dbt_staging"."stg_produk__dbt_tmp"
    
    
  as (
    -- CONTOH LENGKAP.


WITH sumber AS (
    SELECT * FROM "nusamart_dw"."staging"."produk_gabungan"
)

SELECT produk_id,
       sku,
       nama_produk,
       merek,
       kode_kategori   AS kategori,
       berat_gram,
       mulai_berlaku,
       selesai_berlaku,
       baris_kini,
       sumber          AS sistem_asal
FROM   sumber
  );