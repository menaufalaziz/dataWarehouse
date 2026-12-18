
  
    

  create  table "nusamart_dw"."dbt_mart"."dim_toko__dbt_tmp"
  
  
    as
  
  (
    

WITH toko AS (
    SELECT * FROM "nusamart_dw"."dbt_staging"."stg_toko"
),

bernomor AS (
    SELECT ROW_NUMBER() OVER (ORDER BY toko_id) AS toko_key,
           toko_id, kode_toko, nama_toko, kota, provinsi, tipe_toko,
           sistem_asal
    FROM   toko
),

unknown AS (
    SELECT -1                     AS toko_key,
           -1                     AS toko_id,
           'TIDAK-DIKETAHUI'      AS kode_toko,
           'Tidak Diketahui'      AS nama_toko,
           'Tidak Diketahui'      AS kota,
           'Tidak Diketahui'      AS provinsi,
           'Tidak Diketahui'      AS tipe_toko,
           'sistem'               AS sistem_asal
)

SELECT * FROM bernomor
UNION ALL
SELECT * FROM unknown
  );
  