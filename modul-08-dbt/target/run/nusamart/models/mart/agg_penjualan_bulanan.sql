
  
    

  create  table "nusamart_dw"."dbt_mart"."agg_penjualan_bulanan__dbt_tmp"
  
  
    as
  
  (
    -- Agregat bulanan di atas fct_penjualan. Uji total_penjualan_konsisten
-- membandingkan totalnya dengan fakta: bila keduanya berbeda, agregat ini
-- belum dibangun ulang sesudah fakta berubah.


SELECT date_trunc('month', tanggal_transaksi)::DATE AS bulan,
       sistem_asal,
       COUNT(*)       AS baris,
       SUM(kuantitas) AS unit_terjual,
       SUM(subtotal)  AS nilai_penjualan,
       
    CURRENT_TIMESTAMP           AS dibangun_pada,
    '3e205a09-42a4-48e4-9f83-146ac89cabf8'       AS dbt_invocation_id,
    'agg_penjualan_bulanan'           AS dibangun_oleh_model

FROM   "nusamart_dw"."dbt_mart"."fct_penjualan"
GROUP  BY 1, 2
  );
  