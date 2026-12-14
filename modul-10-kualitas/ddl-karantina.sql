-- =============================================================================
-- Tabel karantina aturan bisnis. Berbeda dari karantina.fakta_penjualan_ditolak
-- Modul 5, yang menampung baris yang ditolak CHECK saat pemuatan, tabel ini
-- menampung transaksi yang lolos constraint tetapi melanggar aturan bisnis.
CREATE TABLE IF NOT EXISTS gudang.karantina_penjualan (
  karantina_id  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  batch_id      BIGINT      NOT NULL,
  aturan        VARCHAR(60) NOT NULL,   -- aturan yang dilanggar
  alasan        TEXT        NOT NULL,   -- keterangan bagi manusia
  ditemukan     TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP,
  ditinjau      BOOLEAN     NOT NULL DEFAULT FALSE,
  baris_asli    JSONB       NOT NULL    -- salinan utuh transaksi sumber
);

-- Satu transaksi hanya boleh dikarantina sekali per aturan per batch.
CREATE UNIQUE INDEX IF NOT EXISTS ux_karantina_penjualan
  ON gudang.karantina_penjualan
     (batch_id, aturan, (baris_asli->>'sumber'), (baris_asli->>'transaksi_id'));

SELECT column_name, data_type
FROM   information_schema.columns
WHERE  table_schema = 'gudang' AND table_name = 'karantina_penjualan'
ORDER  BY ordinal_position;
