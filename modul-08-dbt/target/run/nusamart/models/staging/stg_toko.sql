
  create view "nusamart_dw"."dbt_staging"."stg_toko__dbt_tmp"
    
    
  as (
    -- Pola stg_penjualan.sql: view, source(), dan nama kolom yang diseragamkan.


WITH sumber AS (
    SELECT * FROM "nusamart_dw"."staging"."toko_gabungan"
)

SELECT toko_id,
       kode_toko,
       nama_toko,
       kota,
       provinsi,
       tipe_toko,
       sumber          AS sistem_asal
FROM   sumber
  );