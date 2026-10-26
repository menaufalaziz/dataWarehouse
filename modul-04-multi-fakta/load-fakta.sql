
-- Membangun periodic snapshot

INSERT INTO fakta_persediaan_harian (
  tanggal_key, produk_key, toko_key, saldo_awal, masuk, keluar, saldo_akhir)
SELECT dt.tanggal_key, dp.produk_key, dtk.toko_key,
       s.saldo_awal, s.masuk, s.keluar, s.saldo_akhir
FROM   staging_persediaan s
JOIN   dim_tanggal dt  ON dt.tanggal  = s.tanggal
JOIN   dim_toko    dtk ON dtk.toko_id = s.toko_id
JOIN   dim_produk  dp
       ON  dp.produk_id = s.produk_id
       AND s.tanggal   >= dp.mulai_berlaku
       AND s.tanggal   <  dp.selesai_berlaku;

SELECT (SELECT COUNT(*) FROM staging_persediaan)      AS baris_staging,
       COUNT(*)                                       AS baris_fakta,
       COUNT(DISTINCT toko_key)                       AS toko,
       COUNT(DISTINCT produk_key)                     AS produk,
       COUNT(DISTINCT tanggal_key)                    AS hari,
       COUNT(*) FILTER (WHERE saldo_akhir <> saldo_awal + masuk - keluar)
                                                      AS saldo_tidak_konsisten
FROM   fakta_persediaan_harian;