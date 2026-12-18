
    
    select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
  -- =============================================================================
-- Uji singular: transaksi tiba paling lambat tiga hari sesudah terjadi.
--
-- Tanggal batch diwakili tanggal transaksi terbaru pada batch itu, karena
-- waktu_muat pada dim_audit adalah jam dinding saat pipeline dijalankan dan
-- berbeda di setiap laptop. Batch 0 dikecualikan: batch itu memuat seluruh
-- riwayat sekaligus, sehingga "terlambat" tidak bermakna di sana.
--
-- Dimensi kualitas : timeliness
-- Tingkat keparahan: warn -- barisnya benar dan tetap masuk ke hari
--                    terjadinya; yang perlu diketahui hanyalah bahwa angka
--                    hari-hari itu berubah sesudah dilaporkan
-- =============================================================================


WITH per_batch AS (
    SELECT a.batch_id,
           f.sistem_asal,
           f.transaksi_id,
           f.tanggal_transaksi,
           MAX(f.tanggal_transaksi) OVER (PARTITION BY a.batch_id) AS tanggal_batch
    FROM   "nusamart_dw"."dbt_mart"."fct_penjualan" f
    JOIN   "nusamart_dw"."dbt_mart"."dim_audit" a ON a.audit_key = f.audit_key
    WHERE  a.batch_id > 0
)
SELECT batch_id,
       sistem_asal,
       transaksi_id,
       tanggal_transaksi,
       tanggal_batch - tanggal_transaksi AS terlambat_hari
FROM   per_batch
WHERE  tanggal_batch - tanggal_transaksi > 3
  
  
      
    ) dbt_internal_test