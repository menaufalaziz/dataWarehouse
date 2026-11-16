CREATE SCHEMA IF NOT EXISTS gudang;

CREATE TABLE IF NOT EXISTS gudang.audit_muat (
    batch_id      INTEGER   NOT NULL,
    tahap         TEXT      NOT NULL,
    sumber        TEXT      NOT NULL,
    baris_dibaca  INTEGER   NOT NULL DEFAULT 0,
    baris_dimuat  INTEGER   NOT NULL DEFAULT 0,
    baris_unknown INTEGER   NOT NULL DEFAULT 0,
    mulai         TIMESTAMP,
    selesai       TIMESTAMP,
    PRIMARY KEY (batch_id, tahap, sumber)
);

-- DRAF: sesuaikan dengan naskah Bagian D.2.
-- Kunci dimensi default -1 = baris unknown (bukan NULL, bukan dibuang).
CREATE TABLE IF NOT EXISTS gudang.fakta_penjualan (
    tanggal_key    INTEGER       NOT NULL,
    produk_key     INTEGER       NOT NULL DEFAULT -1,
    pelanggan_key  INTEGER       NOT NULL DEFAULT -1,
    toko_key       INTEGER       NOT NULL DEFAULT -1,
    sumber         TEXT          NOT NULL,
    nomor_struk    TEXT,
    kuantitas      NUMERIC(10,3),
    harga_satuan   NUMERIC(12,2),
    diskon         NUMERIC(12,2),
    subtotal       NUMERIC(14,2),
    batch_id       INTEGER       NOT NULL
);

CREATE INDEX IF NOT EXISTS ix_fakta_penjualan_tanggal
    ON gudang.fakta_penjualan (tanggal_key);
