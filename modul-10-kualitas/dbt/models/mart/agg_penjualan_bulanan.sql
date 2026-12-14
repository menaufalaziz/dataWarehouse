-- =============================================================================
-- Agregat bulanan di atas fct_penjualan. Uji total_penjualan_konsisten
-- membandingkan totalnya dengan fakta: bila keduanya berbeda, agregat ini
-- belum dibangun ulang sesudah fakta berubah.
{{ config(materialized='table') }}

SELECT date_trunc('month', tanggal_transaksi)::DATE AS bulan,
       sistem_asal,
       COUNT(*)       AS baris,
       SUM(kuantitas) AS unit_terjual,
       SUM(subtotal)  AS nilai_penjualan,
       {{ kolom_audit() }}
FROM   {{ ref('fct_penjualan') }}
GROUP  BY 1, 2
