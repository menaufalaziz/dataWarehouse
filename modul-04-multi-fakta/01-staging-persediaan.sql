-- =============================================================================
-- Modul 04 -- Tabel staging untuk persediaan, promosi, dan retur
-- Dijalankan pada: nusamart_dw (port 5434)
--
--   Editor SQL Workbench (server dw), atau dari Terminal mata kuliah:
--     psql -p 5434 -d nusamart_dw -f modul-04-multi-fakta/01-staging-persediaan.sql
--
-- Melanjutkan pola Modul 2: staging menyalin sumber apa adanya, pembersihan
-- dan pemetaan kunci terjadi saat pemuatan fakta.
-- =============================================================================
SET
  client_min_messages = warning;

-- sembunyikan NOTICE dari ... IF EXISTS
DROP TABLE IF EXISTS staging_persediaan;

DROP TABLE IF EXISTS staging_promosi_produk;

DROP TABLE IF EXISTS staging_promosi;

DROP TABLE IF EXISTS staging_retur_item;

DROP TABLE IF EXISTS staging_retur;

-- Grain sumber: satu produk di satu toko pada satu hari.
CREATE TABLE staging_persediaan (
  tanggal DATE,
  toko_id INTEGER,
  produk_id INTEGER,
  saldo_awal NUMERIC(12, 2),
  masuk NUMERIC(12, 2),
  keluar NUMERIC(12, 2),
  saldo_akhir NUMERIC(12, 2)
);

CREATE TABLE staging_promosi (
  promosi_id INTEGER,
  kode_promo VARCHAR(20),
  nama_promosi VARCHAR(120),
  tipe_promosi VARCHAR(40),
  mulai DATE,
  selesai DATE
);

CREATE TABLE staging_promosi_produk (promosi_id INTEGER, produk_id INTEGER);

-- Proses retur: satu baris per pengajuan, beserta tanggal setiap tonggaknya.
CREATE TABLE staging_retur (
  retur_id INTEGER,
  transaksi_id BIGINT,
  tanggal_pengajuan DATE,
  tanggal_disetujui DATE,
  tanggal_barang_diterima DATE,
  tanggal_dana_kembali DATE,
  alasan VARCHAR(60),
  status VARCHAR(20)
);

CREATE TABLE staging_retur_item (
  retur_id INTEGER,
  produk_id INTEGER,
  kuantitas NUMERIC(10, 3)
);

-- =============================================================================
-- Pemindahan dari sumber, lewat tabel asing src_oltp.* (Modul 2,
-- 00-fdw-sumber.sql).
-- =============================================================================
INSERT INTO
  staging_persediaan
SELECT
  tanggal,
  toko_id,
  produk_id,
  saldo_awal,
  masuk,
  keluar,
  saldo_akhir
FROM
  src_oltp.persediaan_harian;

INSERT INTO
  staging_promosi
SELECT
  promosi_id,
  kode_promo,
  nama_promosi,
  tipe,
  mulai,
  selesai
FROM
  src_oltp.promosi;

INSERT INTO
  staging_promosi_produk
SELECT
  promosi_id,
  produk_id
FROM
  src_oltp.promosi_produk;

INSERT INTO
  staging_retur
SELECT
  retur_id,
  transaksi_id,
  tanggal_pengajuan,
  tanggal_disetujui,
  tanggal_barang_diterima,
  tanggal_dana_kembali,
  alasan,
  status
FROM
  src_oltp.retur;

INSERT INTO
  staging_retur_item
SELECT
  retur_id,
  produk_id,
  kuantitas
FROM
  src_oltp.retur_item;

-- -----------------------------------------------------------------------------
-- Pemeriksaan grain sumber SEBELUM memuat fakta.
--
-- Periodic snapshot memakai primary key gabungan (tanggal, produk, toko).
-- Bila sumber memuat lebih dari satu baris untuk kombinasi itu, pemuatan akan
-- ditolak -- dan lebih baik mengetahuinya sekarang daripada di tengah INSERT.
-- -----------------------------------------------------------------------------
SELECT
  COUNT(*) AS kombinasi_ganda
FROM
  (
    SELECT
      tanggal,
      toko_id,
      produk_id
    FROM
      staging_persediaan
    GROUP BY
      tanggal,
      toko_id,
      produk_id
    HAVING
      COUNT(*) > 1
  ) x;

-- Perkiraan ukuran factless fact sebelum dimuat: jumlah produk per promosi
-- dikalikan lama promosi. Angka ini menentukan apakah pemuatan perlu dibatasi
-- lebih ketat daripada satu tahun.
SELECT
  sp.kode_promo,
  COUNT(DISTINCT spp.produk_id) AS jumlah_produk,
  (sp.selesai - sp.mulai + 1) AS lama_hari,
  COUNT(DISTINCT spp.produk_id) * (sp.selesai - sp.mulai + 1) AS perkiraan_baris
FROM
  staging_promosi sp
  JOIN staging_promosi_produk spp ON spp.promosi_id = sp.promosi_id
WHERE
  EXTRACT(
    YEAR
    FROM
      sp.mulai
  ) = 2024
GROUP BY
  sp.kode_promo,
  sp.mulai,
  sp.selesai
ORDER BY
  perkiraan_baris DESC,
  sp.kode_promo;

-- Rentang tanggal persediaan, untuk memastikan dim_tanggal mencakupnya.
SELECT
  MIN(tanggal) AS mulai,
  MAX(tanggal) AS selesai,
  COUNT(DISTINCT tanggal) AS jumlah_hari,
  COUNT(DISTINCT produk_id) AS jumlah_produk,
  COUNT(DISTINCT toko_id) AS jumlah_toko
FROM
  staging_persediaan;
