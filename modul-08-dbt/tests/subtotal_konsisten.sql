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
{{ config(severity='error') }}

SELECT transaksi_id,
       sistem_asal,
       tanggal_transaksi,
       kuantitas,
       harga_satuan,
       diskon,
       subtotal,
       ROUND(kuantitas * harga_satuan - diskon, 2) AS hitungan
FROM   {{ ref('fct_penjualan') }}
WHERE  ROUND(kuantitas * harga_satuan - diskon, 2) <> ROUND(subtotal, 2)
