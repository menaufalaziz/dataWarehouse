
    
    select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
  -- =============================================================================
-- Uji singular: subtotal setiap baris fakta sama dengan hitungannya.
--
-- Mengembalikan baris yang subtotalnya bukan ROUND(kuantitas x harga_satuan
-- - diskon, 2). Baris itu seharusnya sudah dikarantina sebelum dbt build.
--
-- Dimensi kualitas : consistency
-- Tingkat keparahan: error -- subtotal yang salah langsung mengubah angka
--                    penjualan pada setiap laporan
-- =============================================================================


SELECT transaksi_id,
       sistem_asal,
       tanggal_transaksi,
       kuantitas,
       harga_satuan,
       diskon,
       subtotal,
       ROUND(kuantitas * harga_satuan - diskon, 2) AS hitungan
FROM   "nusamart_dw"."dbt_mart"."fct_penjualan"
WHERE  ROUND(kuantitas * harga_satuan - diskon, 2) <> ROUND(subtotal, 2)
  
  
      
    ) dbt_internal_test