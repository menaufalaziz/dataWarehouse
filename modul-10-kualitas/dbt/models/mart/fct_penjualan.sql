-- =============================================================================
-- Fakta penjualan versi dbt. Grain dan aturannya sama dengan
-- gudang.fakta_penjualan: LEFT JOIN, kunci kosong ke -1, pencarian versi
-- produk memakai rentang tanggal transaksi, baris yang melanggar aturan
-- karantina Modul 5 tidak masuk fakta, dan transaksi yang dikarantina aturan
-- bisnis Modul 10 juga tidak.
{{ config(materialized='table') }}

WITH penjualan AS (
    SELECT s.*
    FROM   {{ ref('stg_penjualan') }} s
    WHERE  s.kuantitas > 0
      AND  s.harga_satuan > 0
      AND  s.diskon >= 0
      AND  s.diskon <= s.kuantitas * s.harga_satuan
      AND  NOT EXISTS (
             SELECT 1
             FROM   {{ source('gudang', 'karantina_penjualan') }} k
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
       {{ kolom_audit() }}
FROM       penjualan f
LEFT JOIN  {{ ref('dim_produk') }} p
       ON  p.produk_id = f.produk_id
       AND f.tanggal_transaksi >= p.mulai_berlaku
       AND f.tanggal_transaksi <  p.selesai_berlaku
LEFT JOIN  {{ ref('dim_toko') }} t
       ON  t.toko_id = f.toko_id
LEFT JOIN  {{ ref('dim_audit') }} a
       ON  a.batch_id = f.batch_id
       AND a.sumber   = f.sistem_asal
