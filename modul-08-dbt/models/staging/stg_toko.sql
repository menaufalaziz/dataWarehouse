-- Pola stg_penjualan.sql: view, source(), dan nama kolom yang diseragamkan.
{{ config(materialized='view') }}

WITH sumber AS (
    SELECT * FROM {{ source('nusamart', 'toko_gabungan') }}
)

SELECT toko_id,
       kode_toko,
       nama_toko,
       kota,
       provinsi,
       tipe_toko,
       sumber          AS sistem_asal
FROM   sumber