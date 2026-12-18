
  
    

  create  table "nusamart_dw"."dbt_mart"."fct_penjualan__dbt_tmp"
  
  
    as
  
  (
    

WITH penjualan AS (
    SELECT s.*
    FROM   "nusamart_dw"."dbt_staging"."stg_penjualan" s
    WHERE  s.kuantitas > 0
      AND  s.harga_satuan > 0
      AND  s.diskon >= 0
      AND  s.diskon <= s.kuantitas * s.harga_satuan
      AND  NOT EXISTS (
             SELECT 1
             FROM   "nusamart_dw"."gudang"."karantina_penjualan" k
             WHERE  k.baris_asli->>'sumber' = s.sistem_asal
               AND  (k.baris_asli->>'transaksi_id')::BIGINT = s.transaksi_id)
)

SELECT f.transaksi_id,
       f.nomor_struk,
       COALESCE(p.produk_key, -1)  AS produk_key,
       COALESCE(t.toko_key, -1)    AS toko_key,
       COALESCE(a.audit_key, -1)   AS audit_key,
       f.tanggal_transaksi,
       f.sistem_asal,
       f.kuantitas,
       f.harga_satuan,
       f.diskon,
       f.subtotal,
       
    CURRENT_TIMESTAMP           AS dibangun_pada,
    '3e205a09-42a4-48e4-9f83-146ac89cabf8'       AS dbt_invocation_id,
    'fct_penjualan'           AS dibangun_oleh_model

FROM       penjualan f
LEFT JOIN "nusamart_dw"."dbt_mart"."dim_produk" p
       ON  p.produk_id = f.produk_id
       AND f.tanggal_transaksi >= p.mulai_berlaku
       AND f.tanggal_transaksi <  p.selesai_berlaku
LEFT JOIN  "nusamart_dw"."dbt_mart"."dim_toko" t
       ON  t.toko_id = f.toko_id
LEFT JOIN  "nusamart_dw"."dbt_mart"."dim_audit" a
       ON  a.batch_id = f.batch_id
       AND a.sumber   = f.sistem_asal
  );
  