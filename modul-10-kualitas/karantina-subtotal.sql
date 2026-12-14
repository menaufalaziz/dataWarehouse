-- =============================================================================
-- Aturan subtotal_konsisten: subtotal = ROUND(kuantitas x harga_satuan - diskon, 2).
-- Dijalankan sesudah pipeline Modul 7 untuk setiap batch, lalu dbt build.
-- Idempoten: menjalankannya berulang kali memberi isi karantina dan fakta yang sama.
\set ON_ERROR_STOP on

BEGIN;

-- 1. Hapus hasil aturan ini dari jalan sebelumnya (pola hapus-lalu-muat Modul 7).
DELETE FROM gudang.karantina_penjualan WHERE aturan = 'subtotal_konsisten';

-- 2. Karantina satu baris per transaksi. Satu baris struk yang subtotalnya
--    salah membuat total struk itu tidak dapat dipercaya, sehingga seluruh
--    struk disisihkan; baris_asli menyimpan SEMUA baris struknya, termasuk yang
--    benar, sehingga tidak ada yang hilang tanpa jejak.
INSERT INTO gudang.karantina_penjualan (batch_id, aturan, alasan, baris_asli)
SELECT s.batch_id,
       'subtotal_konsisten',
       format('%s dari %s baris struk: subtotal tidak sama dengan kuantitas x harga - diskon, kelebihan %s',
              COUNT(*) FILTER (WHERE s.tidak_cocok), COUNT(*),
              SUM(s.subtotal - s.hitungan) FILTER (WHERE s.tidak_cocok)),
       jsonb_build_object(
         'sumber',          s.sumber,
         'transaksi_id',    s.transaksi_id,
         'nomor_struk',     MIN(s.nomor_struk),
         'waktu_transaksi', MIN(s.waktu_transaksi),
         'baris',           jsonb_agg(to_jsonb(s) ORDER BY s.produk_id))
FROM ( SELECT g.*,
              ROUND(g.kuantitas * g.harga_satuan - g.diskon, 2) AS hitungan,
              ROUND(g.kuantitas * g.harga_satuan - g.diskon, 2)
                <> ROUND(g.subtotal, 2)                         AS tidak_cocok
       FROM   staging.penjualan_gabungan g
       WHERE  g.status <> 'BATAL' ) s
GROUP  BY s.batch_id, s.sumber, s.transaksi_id
HAVING bool_or(s.tidak_cocok);

-- 3. Keluarkan transaksi terkarantina dari fakta. Data mentah di sumber dan
--    staging tidak disentuh.
DELETE FROM gudang.fakta_penjualan f
USING  gudang.karantina_penjualan k
WHERE  k.aturan = 'subtotal_konsisten'
  AND  f.sumber_asal  = k.baris_asli->>'sumber'
  AND  f.transaksi_id = (k.baris_asli->>'transaksi_id')::BIGINT;

COMMIT;

SELECT batch_id,
       COUNT(*)                                         AS transaksi,
       SUM(jsonb_array_length(baris_asli->'baris'))     AS baris_struk
FROM   gudang.karantina_penjualan
WHERE  aturan = 'subtotal_konsisten'
GROUP  BY batch_id
ORDER  BY batch_id;
