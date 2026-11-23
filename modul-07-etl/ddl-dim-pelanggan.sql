-- =============================================================================
-- Modul 07 -- Dimensi pelanggan dan perluasan gudang untuk tiga sumber
-- Dijalankan pada: nusamart_dw (port 5434)
--
--   Dari Terminal mata kuliah:
--     psql -p 5434 -d nusamart_dw -f modul-07-etl/ddl-dim-pelanggan.sql
--
-- Aman dijalankan ulang: setiap objek memakai IF NOT EXISTS atau
-- ON CONFLICT DO NOTHING.
-- =============================================================================

\set on_error_stop on
SET client_min_messages = warning;

-- -----------------------------------------------------------------------------
-- 1. dim_pelanggan: SCD-2 dengan kedua penjaga Modul 3 (satu baris kini per
--    pelanggan, rentang berlaku tidak beririsan). pelanggan_id adalah master id
--    hasil object identification, bukan id salah satu sumber.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS gudang.dim_pelanggan (
  pelanggan_key   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  pelanggan_id    INTEGER      NOT NULL,   -- master id hasil identifikasi
  nama            VARCHAR(120) NOT NULL,
  kota            VARCHAR(60),
  segmen          VARCHAR(30),
  sumber_asal     VARCHAR(10)  NOT NULL,   -- sumber yang memenangkan nilai
  mulai_berlaku   DATE    NOT NULL,
  selesai_berlaku DATE    NOT NULL,
  baris_kini      BOOLEAN NOT NULL,
  versi           SMALLINT NOT NULL,
  CONSTRAINT ex_dim_pelanggan_rentang EXCLUDE USING gist (
    pelanggan_id WITH =,
    daterange(mulai_berlaku, selesai_berlaku, '[)') WITH &&)
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_dim_pelanggan_kini
  ON gudang.dim_pelanggan (pelanggan_id) WHERE baris_kini;

-- Baris unknown berkunci -1, sebagaimana Modul 5: pembeli tanpa kartu anggota
-- dan anggota yang tidak dikenali menunjuk baris ini, bukan NULL.
INSERT INTO gudang.dim_pelanggan (
  pelanggan_key, pelanggan_id, nama, kota, segmen, sumber_asal,
  mulai_berlaku, selesai_berlaku, baris_kini, versi)
OVERRIDING SYSTEM VALUE
VALUES (-1, -1, 'Tidak Diketahui', 'Tidak Diketahui', 'Tidak Diketahui',
        'tidak ada', DATE '1900-01-01', DATE '9999-12-31', TRUE, 1)
ON CONFLICT DO NOTHING;

-- -----------------------------------------------------------------------------
-- 2. Kolom baru pada tabel yang sudah ada. Menambah kolom berdefault konstan
--    hanya mengubah katalog, sehingga cepat meskipun fakta berisi jutaan baris.
--    Seluruh baris lama berasal dari sumber utama.
-- -----------------------------------------------------------------------------
ALTER TABLE gudang.dim_produk
  ADD COLUMN IF NOT EXISTS sumber_asal VARCHAR(10) NOT NULL DEFAULT 'oltp';

ALTER TABLE gudang.fakta_penjualan
  ADD COLUMN IF NOT EXISTS sumber_asal VARCHAR(10) NOT NULL DEFAULT 'oltp',
  ADD COLUMN IF NOT EXISTS pelanggan_key INTEGER NOT NULL DEFAULT -1
    CONSTRAINT fk_fp_pelanggan REFERENCES gudang.dim_pelanggan (pelanggan_key);

ALTER TABLE karantina.fakta_penjualan_ditolak
  ADD COLUMN IF NOT EXISTS pelanggan_key INTEGER,
  ADD COLUMN IF NOT EXISTS sumber_asal VARCHAR(10) NOT NULL DEFAULT 'oltp';

-- -----------------------------------------------------------------------------
-- 3. Staging pipeline. produk_sumber dan pelanggan_master dikosongkan lalu
--    diisi ulang pada setiap jalan. penjualan_gabungan MENAMPUNG seluruh baris
--    struk yang pernah dimuat dari ketiga sumber: setiap jalan mengganti
--    transaksi batch-nya saja, dan Modul 8 membangun ulang fakta darinya.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS staging.produk_sumber (
  produk_id    INTEGER,
  sku          VARCHAR(20),
  nama_produk  VARCHAR(150),
  merek        VARCHAR(60),
  kategori     VARCHAR(60),
  satuan       VARCHAR(15),
  berat_gram   NUMERIC(10,2),
  harga_jual   NUMERIC(12,2),
  sumber_asal  VARCHAR(10)
);

CREATE TABLE IF NOT EXISTS staging.pelanggan_master (
  pelanggan_id INTEGER,
  nama         VARCHAR(120),
  kota         VARCHAR(60),
  segmen       VARCHAR(30),
  sumber_asal  VARCHAR(10)
);

CREATE TABLE IF NOT EXISTS staging.penjualan_gabungan (
  batch_id            BIGINT,
  sumber              VARCHAR(10),
  transaksi_id        BIGINT,
  nomor_struk         VARCHAR(25),
  toko_id             INTEGER,
  pelanggan_master_id INTEGER,
  jenis_pembeli       VARCHAR(15),
  waktu_transaksi     TIMESTAMP,
  metode_bayar        VARCHAR(30),
  status              VARCHAR(20),
  produk_id           INTEGER,
  kuantitas           NUMERIC(10,3),
  harga_satuan        NUMERIC(12,2),
  diskon              NUMERIC(12,2),
  subtotal            NUMERIC(14,2)
);

CREATE INDEX IF NOT EXISTS ix_penjualan_gabungan_batch
  ON staging.penjualan_gabungan (batch_id);
CREATE INDEX IF NOT EXISTS ix_penjualan_gabungan_transaksi
  ON staging.penjualan_gabungan (sumber, transaksi_id);

SELECT conname AS nama, CASE contype WHEN 'p' THEN 'primary key'
                                     WHEN 'x' THEN 'exclusion' END AS jenis
FROM   pg_constraint
WHERE  conrelid = 'gudang.dim_pelanggan'::regclass
ORDER  BY 1;
