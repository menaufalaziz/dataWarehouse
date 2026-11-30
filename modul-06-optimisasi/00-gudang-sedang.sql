-- =============================================================================
-- Modul 06 -- Membangun ulang gudang Modul 2-5 di atas dataset SEDANG
-- Dijalankan pada: nusamart_dw (port 5434), sesudah dataset sedang dimuat
--
--   Dari Terminal mata kuliah:
--     psql -X -q -p 5434 -d nusamart_dw -v on_error_stop=1 \
--       -f modul-06-optimisasi/00-gudang-sedang.sql > modul-06-optimisasi/log-gudang-sedang.txt
--
-- Isinya adalah langkah Prosedur Praktikum Terbimbing Modul 2 sampai 5, persis
-- dan berurutan: blok yang menulis ke gudang serta skrip unduhan yang
-- dijalankan dari Terminal. Blok pemeriksaan, peragaan yang memang harus
-- ditolak, dan langkah sekali-per-laptop tidak diikutkan.
--
-- PERHATIAN: skema gudang, staging, mart, dan karantina DIHAPUS lalu dibangun
-- ulang. Objek yang Anda buat sendiri di sana (misalnya untuk Tugas) ikut
-- terhapus; jalankan kembali skrip Anda sendiri sesudahnya bila diperlukan.
-- Server asing src_oltp (Modul 2) tidak disentuh.
--
-- Setiap langkah yang mengisi atau mengubah tabel diikuti ANALYZE tabel itu.
-- Pada tutorial kecil, autovacuum sempat menganalisis tabel sebelum langkah
-- berikutnya; pada dataset sedang, query yang direncanakan tanpa statistik
-- (misalnya UPDATE flag Modul 4 atas lima juta baris fakta) memilih rencana
-- yang berjalan puluhan kali lebih lama.
--
-- Dibangkitkan scripts/pgd-build-gudang-sedang.py dari modules/module-0[2-5].md;
-- jangan disunting tangan.
-- =============================================================================

\set on_error_stop on
SET client_min_messages = warning;

DROP SCHEMA IF EXISTS gudang, staging, mart, karantina CASCADE;
-- Sisa tabel Modul 2-4 di schema public (bila Modul 5 belum memindahkannya).
DO $$
DECLARE r RECORD;
BEGIN
  FOR r IN SELECT c.relname, c.relkind FROM pg_class c
           JOIN pg_namespace n ON n.oid = c.relnamespace
           WHERE n.nspname = 'public' AND c.relkind IN ('r', 'v', 'm')
             AND c.relname ~ '^(dim|fakta|staging|bridge)_'
  LOOP
    EXECUTE format(CASE r.relkind WHEN 'v' THEN 'DROP VIEW IF EXISTS public.%I CASCADE'
                                  WHEN 'm' THEN 'DROP MATERIALIZED VIEW IF EXISTS public.%I CASCADE'
                                  ELSE 'DROP TABLE IF EXISTS public.%I CASCADE' END, r.relname);
  END LOOP;
END $$;


-- =============================================================================
-- Modul 02
-- =============================================================================

-- module-02.md baris 227
DROP TABLE IF EXISTS dim_tanggal CASCADE;

CREATE TABLE dim_tanggal (
  tanggal_key    INTEGER     PRIMARY KEY,
  tanggal        DATE        NOT NULL UNIQUE,
  hari           SMALLINT    NOT NULL,
  nama_hari      VARCHAR(10) NOT NULL,
  minggu_ke      SMALLINT    NOT NULL,
  bulan          SMALLINT    NOT NULL,
  nama_bulan     VARCHAR(12) NOT NULL,
  kuartal        SMALLINT    NOT NULL,
  tahun          SMALLINT    NOT NULL,
  tahun_bulan    INTEGER     NOT NULL,   -- YYYYMM, untuk pengurutan kronologis
  hari_ke_tahun  SMALLINT    NOT NULL,
  akhir_pekan    BOOLEAN     NOT NULL
);

COMMENT ON TABLE  dim_tanggal IS
  'Kalender harian 2020-2029. Satu baris mewakili satu hari.';
COMMENT ON COLUMN dim_tanggal.tanggal_key IS
  'Kunci berbentuk YYYYMMDD.';

-- module-02.md baris 252
INSERT INTO dim_tanggal (
  tanggal_key, tanggal, hari, nama_hari, minggu_ke, bulan, nama_bulan,
  kuartal, tahun, tahun_bulan, hari_ke_tahun, akhir_pekan)
SELECT TO_CHAR(d, 'YYYYMMDD')::INTEGER,
       d::DATE,
       EXTRACT(DAY     FROM d),
       TO_CHAR(d, 'TMDay'),              -- TM mengikuti lc_time basis data
       EXTRACT(WEEK    FROM d),
       EXTRACT(MONTH   FROM d),
       TO_CHAR(d, 'TMMonth'),
       EXTRACT(QUARTER FROM d),
       EXTRACT(YEAR    FROM d),
       TO_CHAR(d, 'YYYYMM')::INTEGER,
       EXTRACT(DOY     FROM d),
       EXTRACT(ISODOW  FROM d) IN (6, 7)   -- ISO: 6 Sabtu, 7 Minggu
FROM   generate_series(DATE '2020-01-01', DATE '2029-12-31', INTERVAL '1 day') d;
ANALYZE dim_tanggal;

-- module-02.md baris 384: 00-fdw-sumber.sql dilewati -- server asing src_oltp dibuat sekali per laptop (Modul 2) dan tetap berlaku.

-- module-02.md baris 414: modul-02-star-schema/01-staging.sql
-- =============================================================================
-- Modul 02 -- Tabel staging penampung salinan sumber
-- Dijalankan pada: nusamart_dw (port 5434)
--
--   Editor SQL Workbench (server dw), atau dari Terminal mata kuliah:
--     psql -p 5434 -d nusamart_dw -f modul-02-star-schema/01-staging.sql
--
-- Tabel staging menyalin sumber APA ADANYA: tanpa surrogate key, tanpa
-- perbaikan, dan tanpa penyaringan. Pembersihan dan pemetaan kunci terjadi saat
-- pemuatan dimensi dan fakta.
--
-- Pemisahan ini yang membuat pemuatan dapat diulang tanpa menyentuh basis data
-- sumber kembali -- dan pada Modul 5 seluruh tabel ini pindah ke schema
-- "staging" tersendiri.
-- =============================================================================

SET client_min_messages = warning;   -- sembunyikan NOTICE dari DROP ... IF EXISTS

DROP TABLE IF EXISTS staging_penjualan;
DROP TABLE IF EXISTS staging_produk;
DROP TABLE IF EXISTS staging_kategori;
DROP TABLE IF EXISTS staging_toko;

-- -----------------------------------------------------------------------------
-- Tipe kolom sengaja dibuat longgar. Tugas staging adalah menampung, bukan
-- menolak; baris bermasalah harus sampai ke sini agar dapat dihitung dan
-- dijelaskan, bukan gagal diam-diam saat impor.
-- -----------------------------------------------------------------------------
CREATE TABLE staging_toko (
  toko_id       INTEGER,
  kode_toko     VARCHAR(15),
  nama_toko     VARCHAR(100),
  alamat        TEXT,
  kota          VARCHAR(60),
  provinsi      VARCHAR(60),
  tipe_toko     VARCHAR(30),
  luas_m2       NUMERIC(10,2),
  tanggal_buka  DATE
);

CREATE TABLE staging_kategori (
  kategori_id        INTEGER,
  kode_kategori      VARCHAR(20),
  nama_kategori      VARCHAR(60),
  induk_kategori_id  INTEGER
);

CREATE TABLE staging_produk (
  produk_id     INTEGER,
  sku           VARCHAR(20),
  nama_produk   VARCHAR(150),
  kategori_id   INTEGER,
  merek         VARCHAR(60),
  satuan        VARCHAR(15),
  berat_gram    NUMERIC(10,2),
  harga_jual    NUMERIC(12,2),
  harga_pokok   NUMERIC(12,2),
  aktif         BOOLEAN
);

-- Hasil join transaksi dengan transaksi_item pada sumber. Satu baris di sini
-- berpadanan satu lawan satu dengan satu baris struk.
CREATE TABLE staging_penjualan (
  transaksi_id     BIGINT,
  nomor_struk      VARCHAR(25),
  toko_id          INTEGER,
  pelanggan_id     INTEGER,      -- boleh NULL: pembeli tanpa kartu anggota
  waktu_transaksi  TIMESTAMP,
  metode_bayar     VARCHAR(30),
  status           VARCHAR(20),
  produk_id        INTEGER,
  kuantitas        NUMERIC(10,3),  -- skala sumber: satuan kg dan liter berpecahan
  harga_satuan     NUMERIC(12,2),
  diskon           NUMERIC(12,2),
  subtotal         NUMERIC(14,2)
);

-- =============================================================================
-- Pemindahan data dari sumber ke staging.
--
-- Staging diisi dari tabel asing src_oltp.* yang dibuat 00-fdw-sumber.sql;
-- jalankan skrip itu sekali lebih dahulu. Data berpindah langsung dari server
-- source ke server dw tanpa singgah sebagai berkas.
--
-- Perhatikan: penyaringan status TIDAK dilakukan di sini. Baris berstatus BATAL
-- tetap masuk staging agar jumlahnya dapat dihitung, dan disaring saat pemuatan
-- fakta. Menyaring terlalu awal menghilangkan bukti yang diperlukan untuk
-- menjelaskan selisih rekonsiliasi.
-- =============================================================================

INSERT INTO staging_toko
SELECT toko_id, kode_toko, nama_toko, alamat, kota,
       provinsi, tipe_toko, luas_m2, tanggal_buka
FROM   src_oltp.toko;

INSERT INTO staging_kategori
SELECT kategori_id, kode_kategori, nama_kategori, induk_kategori_id
FROM   src_oltp.kategori;

INSERT INTO staging_produk
SELECT produk_id, sku, nama_produk, kategori_id, merek,
       satuan, berat_gram, harga_jual, harga_pokok, aktif
FROM   src_oltp.produk;

INSERT INTO staging_penjualan
SELECT t.transaksi_id, t.nomor_struk, t.toko_id,
       t.pelanggan_id, t.waktu_transaksi, t.metode_bayar,
       t.status, ti.produk_id, ti.kuantitas,
       ti.harga_satuan, ti.diskon, ti.subtotal
FROM   src_oltp.transaksi t
JOIN   src_oltp.transaksi_item ti ON ti.transaksi_id = t.transaksi_id;

-- -----------------------------------------------------------------------------
-- Verifikasi setelah impor. Bandingkan dengan angka COUNT(*) pada sumber.
-- -----------------------------------------------------------------------------
SELECT 'staging_toko'      AS tabel, COUNT(*) AS baris FROM staging_toko
UNION ALL
SELECT 'staging_kategori',  COUNT(*) FROM staging_kategori
UNION ALL
SELECT 'staging_produk',    COUNT(*) FROM staging_produk
UNION ALL
SELECT 'staging_penjualan', COUNT(*) FROM staging_penjualan
ORDER BY tabel;

-- Rincian status pada staging. Angka BATAL di sini menjelaskan selisih antara
-- jumlah baris staging dan jumlah baris fakta.
SELECT status, COUNT(*) AS jumlah
FROM   staging_penjualan
GROUP  BY status
ORDER  BY jumlah DESC;
ANALYZE staging_toko, staging_kategori, staging_produk, staging_penjualan;

-- module-02.md baris 468
DROP TABLE IF EXISTS dim_produk CASCADE;
DROP TABLE IF EXISTS dim_toko   CASCADE;

CREATE TABLE dim_produk (
  produk_key    INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  produk_id     INTEGER      NOT NULL UNIQUE,   -- natural key dari sumber
  sku           VARCHAR(20)  NOT NULL,
  nama_produk   VARCHAR(150) NOT NULL,
  merek         VARCHAR(60),
  kategori      VARCHAR(60),                    -- hierarki yang diratakan
  sub_kategori  VARCHAR(60),
  satuan        VARCHAR(15),
  berat_gram    NUMERIC(10,2)
);

COMMENT ON TABLE  dim_produk IS
  'Satu baris mewakili satu produk. Keadaan terkini saja; histori dibangun pada Modul 3.';
COMMENT ON COLUMN dim_produk.kategori IS
  'Kategori induk hasil perataan hierarki. NULL bila induknya tidak ada di sumber.';
COMMENT ON COLUMN dim_produk.sub_kategori IS
  'Kategori langsung produk. NULL bila produk belum dikategorikan.';

CREATE TABLE dim_toko (
  toko_key      INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  toko_id       INTEGER      NOT NULL UNIQUE,
  kode_toko     VARCHAR(15)  NOT NULL,
  nama_toko     VARCHAR(100) NOT NULL,
  kota          VARCHAR(60),
  provinsi      VARCHAR(60),
  tipe_toko     VARCHAR(30),
  tanggal_buka  DATE
);

COMMENT ON TABLE dim_toko IS
  'Satu baris mewakili satu gerai. Diambil apa adanya dari sumber.';

-- module-02.md baris 511
INSERT INTO dim_toko (toko_id, kode_toko, nama_toko, kota, provinsi,
                      tipe_toko, tanggal_buka)
SELECT toko_id, kode_toko, nama_toko, kota, provinsi, tipe_toko, tanggal_buka
FROM   staging_toko;

INSERT INTO dim_produk (produk_id, sku, nama_produk, merek,
                        kategori, sub_kategori, satuan, berat_gram)
SELECT     p.produk_id, p.sku, p.nama_produk, p.merek,
           induk.nama_kategori AS kategori,
           k.nama_kategori     AS sub_kategori,
           p.satuan, p.berat_gram
FROM       staging_produk p
LEFT JOIN  staging_kategori k     ON k.kategori_id     = p.kategori_id
LEFT JOIN  staging_kategori induk ON induk.kategori_id = k.induk_kategori_id;
ANALYZE dim_toko, dim_produk;

-- module-02.md baris 616
-- Grain: satu baris mewakili satu produk pada satu baris struk penjualan
--        di satu toko pada satu waktu.
DROP TABLE IF EXISTS fakta_penjualan;

CREATE TABLE fakta_penjualan (
  tanggal_key    INTEGER       NOT NULL REFERENCES dim_tanggal(tanggal_key),
  produk_key     INTEGER       NOT NULL REFERENCES dim_produk(produk_key),
  toko_key       INTEGER       NOT NULL REFERENCES dim_toko(toko_key),
  nomor_struk    VARCHAR(25)   NOT NULL,   -- degenerate dimension
  transaksi_id   BIGINT        NOT NULL,   -- penelusuran balik ke sumber
  kuantitas      NUMERIC(10,2) NOT NULL,
  harga_satuan   NUMERIC(12,2) NOT NULL,   -- non-additive
  diskon         NUMERIC(12,2) NOT NULL DEFAULT 0,
  subtotal       NUMERIC(14,2) NOT NULL
);

COMMENT ON TABLE fakta_penjualan IS
  'Grain: satu produk pada satu baris struk penjualan di satu toko pada satu waktu.';
COMMENT ON COLUMN fakta_penjualan.harga_satuan IS
  'Measure non-aditif: disimpan untuk harga rata-rata tertimbang, jangan dijumlahkan.';

-- module-02.md baris 652
INSERT INTO fakta_penjualan (
  tanggal_key, produk_key, toko_key, nomor_struk, transaksi_id,
  kuantitas, harga_satuan, diskon, subtotal)
SELECT dt.tanggal_key,
       dp.produk_key,
       dtk.toko_key,
       s.nomor_struk,
       s.transaksi_id,
       s.kuantitas,
       s.harga_satuan,
       s.diskon,
       s.subtotal
FROM   staging_penjualan s
JOIN   dim_tanggal dt  ON dt.tanggal   = s.waktu_transaksi::DATE
JOIN   dim_produk  dp  ON dp.produk_id = s.produk_id
JOIN   dim_toko    dtk ON dtk.toko_id  = s.toko_id
WHERE  s.status <> 'BATAL';
ANALYZE fakta_penjualan;

-- =============================================================================
-- Modul 03
-- =============================================================================

-- module-03.md baris 259
-- harga_jual belum ada pada Modul 2; ia ditambahkan sekarang karena
-- justru atribut inilah yang akan berubah.
ALTER TABLE dim_produk ADD COLUMN harga_jual      NUMERIC(12,2);
ALTER TABLE dim_produk ADD COLUMN mulai_berlaku   DATE;
ALTER TABLE dim_produk ADD COLUMN selesai_berlaku DATE;
ALTER TABLE dim_produk ADD COLUMN baris_kini      BOOLEAN;
ALTER TABLE dim_produk ADD COLUMN versi           SMALLINT;

-- module-03.md baris 272
-- Baris yang sudah ada menjadi versi pertama, berlaku sejak awal data.
UPDATE dim_produk
SET    mulai_berlaku   = DATE '2020-01-01',
       selesai_berlaku = DATE '9999-12-31',
       baris_kini      = TRUE,
       versi           = 1;

-- Harga diambil dari staging dengan join, bukan subquery per baris.
UPDATE dim_produk d
SET    harga_jual = sp.harga_jual
FROM   staging_produk sp
WHERE  sp.produk_id = d.produk_id;

ALTER TABLE dim_produk ALTER COLUMN mulai_berlaku   SET NOT NULL;
ALTER TABLE dim_produk ALTER COLUMN selesai_berlaku SET NOT NULL;
ALTER TABLE dim_produk ALTER COLUMN baris_kini      SET NOT NULL;

COMMENT ON COLUMN dim_produk.mulai_berlaku   IS 'Awal masa berlaku versi (inklusif).';
COMMENT ON COLUMN dim_produk.selesai_berlaku IS 'Akhir masa berlaku versi (eksklusif); 9999-12-31 untuk versi kini.';
COMMENT ON COLUMN dim_produk.baris_kini      IS 'TRUE hanya pada versi yang berlaku sekarang.';
ANALYZE dim_produk;

-- module-03.md baris 306
-- Constraint Modul 2 kini menghalangi versi kedua.
ALTER TABLE dim_produk DROP CONSTRAINT dim_produk_produk_id_key;

-- Aturan yang benar: satu baris kini per produk.
CREATE UNIQUE INDEX uq_dim_produk_kini
  ON dim_produk (produk_id) WHERE baris_kini;

SELECT COUNT(*)                            AS baris_dimensi,
       COUNT(DISTINCT produk_id)           AS produk_berbeda,
       COUNT(*) FILTER (WHERE baris_kini)  AS baris_kini,
       MAX(versi)                          AS versi_tertinggi,
       COUNT(*) FILTER (WHERE harga_jual IS NULL) AS harga_kosong
FROM   dim_produk;

-- module-03.md baris 365
-- Batas '[)': bawah inklusif, atas eksklusif. selesai_berlaku versi lama
-- boleh sama persis dengan mulai_berlaku versi baru tanpa dianggap beririsan.
ALTER TABLE dim_produk ADD CONSTRAINT ex_dim_produk_rentang
  EXCLUDE USING gist (
    produk_id WITH =,
    daterange(mulai_berlaku, selesai_berlaku, '[)') WITH &&
  );

SELECT conname AS nama_constraint,
       CASE contype WHEN 'p' THEN 'primary key'
                    WHEN 'u' THEN 'unique'
                    WHEN 'x' THEN 'exclusion'
                    WHEN 'c' THEN 'check'
                    WHEN 'f' THEN 'foreign key' END AS jenis
FROM   pg_constraint
WHERE  conrelid = 'dim_produk'::regclass
ORDER  BY contype, conname;

-- module-03.md baris 455: modul-03-scd2/01-skenario-perubahan.sql
-- =============================================================================
-- Modul 03 -- Skenario perubahan produk untuk menguji SCD Type 2
-- Dijalankan pada: nusamart_dw (port 5434)
--
--   Editor SQL Workbench (server dw), atau dari Terminal mata kuliah:
--     psql -p 5434 -d nusamart_dw -f modul-03-scd2/01-skenario-perubahan.sql
--
-- Skrip menyiapkan tiga keadaan berurutan bagi SATU produk terpilih:
--
--   versi 1  sampai 2024-03-01   keadaan awal
--   versi 2  2024-03-01          harga naik            -> Type 2
--   versi 3  2024-08-15          kategori dipindah     -> Type 2
--
-- Produk dipilih dari penjualan, bukan dari surrogate key: produk yang laku
-- pada ketiga jendela versi (sebelum 2024-03-01, di antara kedua perubahan,
-- dan sesudah 2024-08-15), paling sering terjual, lalu sku terkecil. Dengan
-- dataset yang sama, produk yang sama terpilih di seluruh kelas, dan pemuatan
-- ulang fakta pada C.4 benar-benar menunjuk ketiga versinya.
--
-- CATATAN: skrip ini hanya MENYIAPKAN data perubahan. Pemuatannya ke dimensi
-- adalah pekerjaan mahasiswa pada Bagian C.2 -- di situlah SCD-2 dipelajari.
-- =============================================================================

SET client_min_messages = warning;   -- sembunyikan NOTICE dari ... IF EXISTS
DROP TABLE IF EXISTS staging_produk_perubahan;

CREATE TABLE staging_produk_perubahan (
  batch          SMALLINT     NOT NULL,   -- urutan pemuatan, satu batch sekali
  produk_id      INTEGER      NOT NULL,
  sku            VARCHAR(20)  NOT NULL,
  nama_produk    VARCHAR(150) NOT NULL,
  merek          VARCHAR(60),
  kategori       VARCHAR(60),
  sub_kategori   VARCHAR(60),
  satuan         VARCHAR(15),
  berat_gram     NUMERIC(10,2),
  harga_jual     NUMERIC(12,2),
  berlaku_sejak  DATE         NOT NULL,
  catatan        TEXT
);

COMMENT ON TABLE staging_produk_perubahan IS
  'Perubahan atribut produk beserta tanggal berlakunya. Satu baris = satu '
  'versi baru yang harus dibentuk oleh pemuatan SCD-2.';
COMMENT ON COLUMN staging_produk_perubahan.batch IS
  'Pemuatan dijalankan SATU BATCH SEKALI, urut menaik. Memuat dua perubahan '
  'atas produk yang sama dalam satu jalan akan menghasilkan dua baris kini '
  'dan ditolak oleh indeks parsial uq_dim_produk_kini.';

-- -----------------------------------------------------------------------------
-- Produk skenario. Diambil dari baris kini dim_produk agar seluruh atribut
-- lain tersalin apa adanya; hanya atribut yang disebut yang berubah.
-- -----------------------------------------------------------------------------
WITH laku AS (
  SELECT s.produk_id, COUNT(*) AS baris
  FROM   staging_penjualan s
  WHERE  s.status <> 'BATAL'
  GROUP  BY s.produk_id
  HAVING COUNT(*) FILTER (WHERE s.waktu_transaksi <  DATE '2024-03-01') > 0
     AND COUNT(*) FILTER (WHERE s.waktu_transaksi >= DATE '2024-03-01'
                            AND s.waktu_transaksi <  DATE '2024-08-15') > 0
     AND COUNT(*) FILTER (WHERE s.waktu_transaksi >= DATE '2024-08-15') > 0
), terpilih AS (
  SELECT d.*
  FROM   dim_produk d
  JOIN   laku l ON l.produk_id = d.produk_id
  WHERE  d.baris_kini
  ORDER  BY l.baris DESC, d.sku
  LIMIT  1
)
INSERT INTO staging_produk_perubahan (
  batch, produk_id, sku, nama_produk, merek, kategori, sub_kategori,
  satuan, berat_gram, harga_jual, berlaku_sejak, catatan)

-- Perubahan 1: harga naik 12 persen sejak 1 Maret 2024.
SELECT 1, t.produk_id, t.sku, t.nama_produk, t.merek, t.kategori, t.sub_kategori,
       t.satuan, t.berat_gram,
       ROUND(t.harga_jual * 1.12, 2),
       DATE '2024-03-01',
       'Penyesuaian harga triwulan pertama'
FROM   terpilih t

UNION ALL

-- Perubahan 2: kategori dipindah, harga tetap seperti hasil perubahan 1.
SELECT 2, t.produk_id, t.sku, t.nama_produk, t.merek,
       'Makanan dan Minuman', 'Minuman Siap Saji',
       t.satuan, t.berat_gram,
       ROUND(t.harga_jual * 1.12, 2),
       DATE '2024-08-15',
       'Penataan ulang kategori oleh bagian pemasaran'
FROM   terpilih t;

-- -----------------------------------------------------------------------------
-- Produk yang terpilih. CATAT produk_id ini: ia dipakai berulang kali pada
-- Bagian C.3, Bagian D, dan latihan mandiri.
-- -----------------------------------------------------------------------------
SELECT DISTINCT produk_id, sku, nama_produk
FROM   staging_produk_perubahan;

SELECT batch, berlaku_sejak, kategori, harga_jual, catatan
FROM   staging_produk_perubahan
ORDER  BY batch;
ANALYZE staging_produk_perubahan;

-- module-03.md baris 530: modul-03-scd2/load-scd2.sql
\set batch 1
-- Pemuatan SCD-2 dim_produk, satu batch sekali:
--   psql -X -q -p 5434 -d nusamart_dw -v on_error_stop=1 -v batch=1 -f modul-03-scd2/load-scd2.sql
\set on_error_stop on

BEGIN;

-- Langkah 1: tutup versi kini yang atribut Type 2-nya berubah.
UPDATE dim_produk d
SET    selesai_berlaku = p.berlaku_sejak,
       baris_kini      = FALSE
FROM   staging_produk_perubahan p
WHERE  d.produk_id  = p.produk_id
  AND  p.batch      = :batch
  AND  d.baris_kini
  AND  (d.harga_jual   IS DISTINCT FROM p.harga_jual
     OR d.kategori     IS DISTINCT FROM p.kategori
     OR d.sub_kategori IS DISTINCT FROM p.sub_kategori
     OR d.merek        IS DISTINCT FROM p.merek);

-- Langkah 2: buka versi baru mulai tanggal perubahan, hanya bila
-- Langkah 1 benar-benar menutup versi kini.
INSERT INTO dim_produk (produk_id, sku, nama_produk, merek, kategori,
                        sub_kategori, satuan, berat_gram, harga_jual,
                        mulai_berlaku, selesai_berlaku, baris_kini, versi)
SELECT p.produk_id, p.sku, p.nama_produk, p.merek, p.kategori,
       p.sub_kategori, p.satuan, p.berat_gram, p.harga_jual,
       p.berlaku_sejak, DATE '9999-12-31', TRUE,
       COALESCE((SELECT MAX(versi) FROM dim_produk d2
                 WHERE d2.produk_id = p.produk_id), 0) + 1
FROM   staging_produk_perubahan p
WHERE  p.batch = :batch
  AND  NOT EXISTS (SELECT 1 FROM dim_produk d
                   WHERE d.produk_id = p.produk_id AND d.baris_kini);

COMMIT;

SELECT versi, harga_jual, kategori, mulai_berlaku, selesai_berlaku, baris_kini
FROM   dim_produk
WHERE  produk_id IN (SELECT produk_id FROM staging_produk_perubahan)
ORDER  BY mulai_berlaku;
ANALYZE dim_produk;

-- module-03.md baris 548: modul-03-scd2/load-scd2.sql
\set batch 2
-- Pemuatan SCD-2 dim_produk, satu batch sekali:
--   psql -X -q -p 5434 -d nusamart_dw -v on_error_stop=1 -v batch=1 -f modul-03-scd2/load-scd2.sql
\set on_error_stop on

BEGIN;

-- Langkah 1: tutup versi kini yang atribut Type 2-nya berubah.
UPDATE dim_produk d
SET    selesai_berlaku = p.berlaku_sejak,
       baris_kini      = FALSE
FROM   staging_produk_perubahan p
WHERE  d.produk_id  = p.produk_id
  AND  p.batch      = :batch
  AND  d.baris_kini
  AND  (d.harga_jual   IS DISTINCT FROM p.harga_jual
     OR d.kategori     IS DISTINCT FROM p.kategori
     OR d.sub_kategori IS DISTINCT FROM p.sub_kategori
     OR d.merek        IS DISTINCT FROM p.merek);

-- Langkah 2: buka versi baru mulai tanggal perubahan, hanya bila
-- Langkah 1 benar-benar menutup versi kini.
INSERT INTO dim_produk (produk_id, sku, nama_produk, merek, kategori,
                        sub_kategori, satuan, berat_gram, harga_jual,
                        mulai_berlaku, selesai_berlaku, baris_kini, versi)
SELECT p.produk_id, p.sku, p.nama_produk, p.merek, p.kategori,
       p.sub_kategori, p.satuan, p.berat_gram, p.harga_jual,
       p.berlaku_sejak, DATE '9999-12-31', TRUE,
       COALESCE((SELECT MAX(versi) FROM dim_produk d2
                 WHERE d2.produk_id = p.produk_id), 0) + 1
FROM   staging_produk_perubahan p
WHERE  p.batch = :batch
  AND  NOT EXISTS (SELECT 1 FROM dim_produk d
                   WHERE d.produk_id = p.produk_id AND d.baris_kini);

COMMIT;

SELECT versi, harga_jual, kategori, mulai_berlaku, selesai_berlaku, baris_kini
FROM   dim_produk
WHERE  produk_id IN (SELECT produk_id FROM staging_produk_perubahan)
ORDER  BY mulai_berlaku;
ANALYZE dim_produk;

-- module-03.md baris 670
TRUNCATE fakta_penjualan;

INSERT INTO fakta_penjualan (
  tanggal_key, produk_key, toko_key, nomor_struk, transaksi_id,
  kuantitas, harga_satuan, diskon, subtotal)
SELECT dt.tanggal_key, dp.produk_key, dtk.toko_key,
       s.nomor_struk, s.transaksi_id,
       s.kuantitas, s.harga_satuan, s.diskon, s.subtotal
FROM   staging_penjualan s
JOIN   dim_tanggal dt  ON dt.tanggal  = s.waktu_transaksi::DATE
JOIN   dim_toko    dtk ON dtk.toko_id = s.toko_id
-- Versi yang berlaku pada saat transaksi terjadi.
JOIN   dim_produk  dp
       ON  dp.produk_id = s.produk_id
       AND s.waktu_transaksi::DATE >= dp.mulai_berlaku
       AND s.waktu_transaksi::DATE <  dp.selesai_berlaku
WHERE  s.status <> 'BATAL';

SELECT COUNT(*) AS baris_fakta, ROUND(SUM(subtotal), 2) AS nilai_total
FROM   fakta_penjualan;
ANALYZE fakta_penjualan;

-- module-03.md baris 765
CREATE TABLE dim_transaksi_flag (
  flag_key      INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  metode_bayar  VARCHAR(30) NOT NULL,
  status        VARCHAR(20) NOT NULL,
  jenis_pembeli VARCHAR(15) NOT NULL,   -- 'anggota' atau 'umum'
  UNIQUE (metode_bayar, status, jenis_pembeli)
);

COMMENT ON TABLE dim_transaksi_flag IS
  'Junk dimension: kombinasi penanda transaksi yang benar-benar muncul.';

-- Hanya kombinasi yang benar-benar muncul pada data.
INSERT INTO dim_transaksi_flag (metode_bayar, status, jenis_pembeli)
SELECT DISTINCT metode_bayar, status,
       CASE WHEN pelanggan_id IS NULL THEN 'umum' ELSE 'anggota' END
FROM   staging_penjualan;

SELECT (SELECT COUNT(*) FROM dim_transaksi_flag)                AS kombinasi_muncul,
       (SELECT COUNT(DISTINCT metode_bayar) FROM staging_penjualan)
       * (SELECT COUNT(DISTINCT status) FROM staging_penjualan)
       * 2                                                       AS kombinasi_kartesian;
ANALYZE dim_transaksi_flag;

-- module-03.md baris 813
CREATE TABLE staging_promosi (
  promosi_id    INTEGER,
  kode_promo    VARCHAR(20),
  nama_promosi  VARCHAR(120),
  tipe_promosi  VARCHAR(40),
  mulai         DATE,
  selesai       DATE
);

INSERT INTO staging_promosi
SELECT promosi_id, kode_promo, nama_promosi, tipe, mulai, selesai
FROM   src_oltp.promosi;

SELECT COUNT(*) AS baris, MIN(mulai) AS mulai_pertama, MAX(selesai) AS selesai_terakhir
FROM   staging_promosi;
ANALYZE staging_promosi;

-- module-03.md baris 846
CREATE TABLE dim_promosi (
  promosi_key         INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  promosi_id          INTEGER     NOT NULL UNIQUE,
  kode_promo          VARCHAR(20) NOT NULL,
  nama_promosi        VARCHAR(120) NOT NULL,
  tipe_promosi        VARCHAR(40),
  tanggal_mulai_key   INTEGER NOT NULL REFERENCES dim_tanggal(tanggal_key),
  tanggal_selesai_key INTEGER NOT NULL REFERENCES dim_tanggal(tanggal_key)
);

COMMENT ON TABLE dim_promosi IS
  'Dimensi promosi. Menunjuk dim_tanggal dalam dua peran: mulai dan selesai.';

INSERT INTO dim_promosi (promosi_id, kode_promo, nama_promosi, tipe_promosi,
                         tanggal_mulai_key, tanggal_selesai_key)
SELECT promosi_id, kode_promo, nama_promosi, tipe_promosi,
       TO_CHAR(mulai,   'YYYYMMDD')::INTEGER,
       TO_CHAR(selesai, 'YYYYMMDD')::INTEGER
FROM   staging_promosi;

-- Kedua view adalah role-playing dimension-nya: tidak ada data yang
-- disalin, keduanya membaca dim_tanggal yang sama.
CREATE VIEW dim_tanggal_mulai AS
  SELECT tanggal_key AS tanggal_mulai_key, tanggal AS tanggal_mulai,
         nama_bulan  AS bulan_mulai,       tahun   AS tahun_mulai
  FROM   dim_tanggal;

CREATE VIEW dim_tanggal_selesai AS
  SELECT tanggal_key AS tanggal_selesai_key, tanggal AS tanggal_selesai,
         nama_bulan  AS bulan_selesai,       tahun   AS tahun_selesai
  FROM   dim_tanggal;
ANALYZE dim_promosi;

-- =============================================================================
-- Modul 04
-- =============================================================================

-- module-04.md baris 249
ALTER TABLE fakta_penjualan ADD COLUMN flag_key INTEGER;

UPDATE fakta_penjualan f
SET    flag_key = fl.flag_key
FROM   (SELECT DISTINCT transaksi_id, metode_bayar, status, pelanggan_id
        FROM   staging_penjualan) s
JOIN   dim_transaksi_flag fl
       ON  fl.metode_bayar  = s.metode_bayar
       AND fl.status        = s.status
       AND fl.jenis_pembeli = CASE WHEN s.pelanggan_id IS NULL
                                   THEN 'umum' ELSE 'anggota' END
WHERE  f.transaksi_id = s.transaksi_id;

SELECT COUNT(*)                                AS baris_fakta,
       COUNT(*) FILTER (WHERE flag_key IS NULL) AS flag_key_kosong
FROM   fakta_penjualan;
ANALYZE fakta_penjualan;

-- module-04.md baris 283
ALTER TABLE fakta_penjualan ALTER COLUMN flag_key SET NOT NULL;
ALTER TABLE fakta_penjualan ADD CONSTRAINT fk_fakta_flag
  FOREIGN KEY (flag_key) REFERENCES dim_transaksi_flag(flag_key);

SELECT fl.status, COUNT(*) AS kombinasi_tak_terpakai
FROM   dim_transaksi_flag fl
WHERE  NOT EXISTS (SELECT 1 FROM fakta_penjualan f WHERE f.flag_key = fl.flag_key)
GROUP  BY fl.status;

-- module-04.md baris 319: modul-04-multi-fakta/01-staging-persediaan.sql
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

SET client_min_messages = warning;   -- sembunyikan NOTICE dari ... IF EXISTS
DROP TABLE IF EXISTS staging_persediaan;
DROP TABLE IF EXISTS staging_promosi_produk;
DROP TABLE IF EXISTS staging_promosi;
DROP TABLE IF EXISTS staging_retur_item;
DROP TABLE IF EXISTS staging_retur;

-- Grain sumber: satu produk di satu toko pada satu hari.
CREATE TABLE staging_persediaan (
  tanggal      DATE,
  toko_id      INTEGER,
  produk_id    INTEGER,
  saldo_awal   NUMERIC(12,2),
  masuk        NUMERIC(12,2),
  keluar       NUMERIC(12,2),
  saldo_akhir  NUMERIC(12,2)
);

CREATE TABLE staging_promosi (
  promosi_id    INTEGER,
  kode_promo    VARCHAR(20),
  nama_promosi  VARCHAR(120),
  tipe_promosi  VARCHAR(40),
  mulai         DATE,
  selesai       DATE
);

CREATE TABLE staging_promosi_produk (
  promosi_id  INTEGER,
  produk_id   INTEGER
);

-- Proses retur: satu baris per pengajuan, beserta tanggal setiap tonggaknya.
CREATE TABLE staging_retur (
  retur_id                 INTEGER,
  transaksi_id             BIGINT,
  tanggal_pengajuan        DATE,
  tanggal_disetujui        DATE,
  tanggal_barang_diterima  DATE,
  tanggal_dana_kembali     DATE,
  alasan                   VARCHAR(60),
  status                   VARCHAR(20)
);

CREATE TABLE staging_retur_item (
  retur_id   INTEGER,
  produk_id  INTEGER,
  kuantitas  NUMERIC(10,3)
);

-- =============================================================================
-- Pemindahan dari sumber, lewat tabel asing src_oltp.* (Modul 2,
-- 00-fdw-sumber.sql).
-- =============================================================================

INSERT INTO staging_persediaan
SELECT tanggal, toko_id, produk_id, saldo_awal, masuk, keluar, saldo_akhir
FROM   src_oltp.persediaan_harian;

INSERT INTO staging_promosi
SELECT promosi_id, kode_promo, nama_promosi, tipe, mulai, selesai
FROM   src_oltp.promosi;

INSERT INTO staging_promosi_produk
SELECT promosi_id, produk_id
FROM   src_oltp.promosi_produk;

INSERT INTO staging_retur
SELECT retur_id, transaksi_id, tanggal_pengajuan, tanggal_disetujui,
       tanggal_barang_diterima, tanggal_dana_kembali, alasan, status
FROM   src_oltp.retur;

INSERT INTO staging_retur_item
SELECT retur_id, produk_id, kuantitas
FROM   src_oltp.retur_item;

-- -----------------------------------------------------------------------------
-- Pemeriksaan grain sumber SEBELUM memuat fakta.
--
-- Periodic snapshot memakai primary key gabungan (tanggal, produk, toko).
-- Bila sumber memuat lebih dari satu baris untuk kombinasi itu, pemuatan akan
-- ditolak -- dan lebih baik mengetahuinya sekarang daripada di tengah INSERT.
-- -----------------------------------------------------------------------------
SELECT COUNT(*) AS kombinasi_ganda
FROM ( SELECT tanggal, toko_id, produk_id
       FROM   staging_persediaan
       GROUP  BY tanggal, toko_id, produk_id
       HAVING COUNT(*) > 1 ) x;

-- Perkiraan ukuran factless fact sebelum dimuat: jumlah produk per promosi
-- dikalikan lama promosi. Angka ini menentukan apakah pemuatan perlu dibatasi
-- lebih ketat daripada satu tahun.
SELECT sp.kode_promo,
       COUNT(DISTINCT spp.produk_id)              AS jumlah_produk,
       (sp.selesai - sp.mulai + 1)                AS lama_hari,
       COUNT(DISTINCT spp.produk_id) * (sp.selesai - sp.mulai + 1)
                                                  AS perkiraan_baris
FROM   staging_promosi sp
JOIN   staging_promosi_produk spp ON spp.promosi_id = sp.promosi_id
WHERE  EXTRACT(YEAR FROM sp.mulai) = 2024
GROUP  BY sp.kode_promo, sp.mulai, sp.selesai
ORDER  BY perkiraan_baris DESC, sp.kode_promo;

-- Rentang tanggal persediaan, untuk memastikan dim_tanggal mencakupnya.
SELECT MIN(tanggal) AS mulai, MAX(tanggal) AS selesai,
       COUNT(DISTINCT tanggal) AS jumlah_hari,
       COUNT(DISTINCT produk_id) AS jumlah_produk,
       COUNT(DISTINCT toko_id)   AS jumlah_toko
FROM   staging_persediaan;
ANALYZE staging_persediaan, staging_promosi, staging_promosi_produk, staging_retur, staging_retur_item;

-- module-04.md baris 355
-- Grain: satu baris mewakili satu produk di satu toko pada akhir satu hari.
CREATE TABLE fakta_persediaan_harian (
  tanggal_key  INTEGER NOT NULL REFERENCES dim_tanggal(tanggal_key),
  produk_key   INTEGER NOT NULL REFERENCES dim_produk(produk_key),
  toko_key     INTEGER NOT NULL REFERENCES dim_toko(toko_key),
  saldo_awal   NUMERIC(12,2) NOT NULL,   -- semi-aditif
  masuk        NUMERIC(12,2) NOT NULL,   -- aditif
  keluar       NUMERIC(12,2) NOT NULL,   -- aditif
  saldo_akhir  NUMERIC(12,2) NOT NULL,   -- semi-aditif
  PRIMARY KEY (tanggal_key, produk_key, toko_key)
);

COMMENT ON TABLE fakta_persediaan_harian IS
  'Grain: satu produk di satu toko pada akhir satu hari. Periodic snapshot.';
COMMENT ON COLUMN fakta_persediaan_harian.saldo_akhir IS
  'Semi-aditif: boleh dijumlahkan lintas produk dan toko, tidak lintas waktu.';

-- module-04.md baris 383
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
ANALYZE fakta_persediaan_harian;

-- module-04.md baris 529
-- Grain: satu baris mewakili satu produk yang tercakup satu promosi
--        pada satu hari.
CREATE TABLE fakta_cakupan_promosi (
  tanggal_key  INTEGER NOT NULL REFERENCES dim_tanggal(tanggal_key),
  produk_key   INTEGER NOT NULL REFERENCES dim_produk(produk_key),
  promosi_key  INTEGER NOT NULL REFERENCES dim_promosi(promosi_key),
  PRIMARY KEY (tanggal_key, produk_key, promosi_key)
);

COMMENT ON TABLE fakta_cakupan_promosi IS
  'Grain: satu produk yang tercakup satu promosi pada satu hari. Factless.';

-- module-04.md baris 550
INSERT INTO fakta_cakupan_promosi (tanggal_key, produk_key, promosi_key)
SELECT dt.tanggal_key, dp.produk_key, dpr.promosi_key
FROM   staging_promosi sp
JOIN   staging_promosi_produk spp ON spp.promosi_id = sp.promosi_id
JOIN   dim_promosi dpr            ON dpr.promosi_id = sp.promosi_id
CROSS  JOIN LATERAL generate_series(sp.mulai, sp.selesai, INTERVAL '1 day') g
JOIN   dim_tanggal dt ON dt.tanggal = g::DATE
JOIN   dim_produk  dp ON dp.produk_id = spp.produk_id
                     AND g::DATE >= dp.mulai_berlaku
                     AND g::DATE <  dp.selesai_berlaku
WHERE  EXTRACT(YEAR FROM sp.mulai) = 2024
ON CONFLICT DO NOTHING;

-- Statistik planner untuk tabel yang baru terisi; tanpa ini query C.3
-- dapat memilih nested loop dan berjalan lebih dari satu menit.
ANALYZE fakta_cakupan_promosi;

SELECT COUNT(*)                     AS baris_factless,
       COUNT(DISTINCT promosi_key)  AS promosi_termuat,
       COUNT(DISTINCT produk_key)   AS produk_tercakup,
       COUNT(DISTINCT tanggal_key)  AS hari_tercakup
FROM   fakta_cakupan_promosi;
ANALYZE fakta_cakupan_promosi;

-- =============================================================================
-- Modul 05
-- =============================================================================

-- module-05.md baris 246: modul-05-fisikal/01-schema.sql
-- =============================================================================
-- Modul 05 -- Penataan schema staging, gudang, dan mart
-- Dijalankan pada: nusamart_dw (port 5434)
--
--   Editor SQL Workbench (server dw), atau dari Terminal mata kuliah:
--     psql -p 5434 -d nusamart_dw -f modul-05-fisikal/01-schema.sql
--
-- ALTER TABLE ... SET SCHEMA hanya mengubah katalog, tidak memindahkan satu
-- byte pun data. Karena itu perintah ini selesai seketika bahkan pada tabel
-- berisi jutaan baris.
-- =============================================================================

-- Pesan per tabel dari blok DO berikut disembunyikan; hasilnya terlihat utuh
-- pada query verifikasi di akhir skrip. Tabel yang namanya tidak dikenali
-- tetap dilaporkan sebagai WARNING.
SET client_min_messages = warning;

CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS gudang;
CREATE SCHEMA IF NOT EXISTS mart;

COMMENT ON SCHEMA staging IS
  'Salinan sumber apa adanya. Boleh kotor. Hanya dibaca proses ETL.';
COMMENT ON SCHEMA gudang IS
  'Dimensi dan fakta yang sudah bersih. Dibaca analis dan proses mart.';
COMMENT ON SCHEMA mart IS
  'Agregat dan view siap saji. Dibaca dashboard dan pengguna akhir.';

-- -----------------------------------------------------------------------------
-- Pemindahan objek. Blok berikut memindahkan setiap tabel ke schema yang
-- sesuai berdasarkan awalan namanya, sehingga tidak perlu disebut satu per
-- satu -- dan tetap benar meskipun sebagian tabel belum atau sudah dipindah.
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  t   RECORD;
  tuj TEXT;
BEGIN
  FOR t IN
    SELECT table_name
    FROM   information_schema.tables
    WHERE  table_schema = 'public' AND table_type = 'BASE TABLE'
    ORDER  BY table_name
  LOOP
    tuj := CASE
             WHEN t.table_name LIKE 'staging\_%' THEN 'staging'
             WHEN t.table_name LIKE 'dim\_%'     THEN 'gudang'
             WHEN t.table_name LIKE 'fakta\_%'   THEN 'gudang'
             WHEN t.table_name LIKE 'bridge\_%'  THEN 'gudang'
             ELSE NULL
           END;

    IF tuj IS NOT NULL THEN
      EXECUTE format('ALTER TABLE public.%I SET SCHEMA %I', t.table_name, tuj);
      RAISE NOTICE 'dipindah: public.% -> %.%', t.table_name, tuj, t.table_name;
    ELSE
      RAISE WARNING 'DILEWATI (tidak dikenali): public.%', t.table_name;
    END IF;
  END LOOP;
END $$;

-- View role-playing Modul 3 ikut berpindah ke gudang.
DO $$
DECLARE v RECORD;
BEGIN
  FOR v IN
    SELECT table_name FROM information_schema.views
    WHERE  table_schema = 'public' AND table_name LIKE 'dim\_%'
  LOOP
    EXECUTE format('ALTER VIEW public.%I SET SCHEMA gudang', v.table_name);
    RAISE NOTICE 'view dipindah: public.% -> gudang.%', v.table_name, v.table_name;
  END LOOP;
END $$;

-- -----------------------------------------------------------------------------
-- Kenyamanan selama sesi laboratorium.
--
-- PERINGATAN: pada skrip yang dikumpulkan, tulis nama lengkap objek. Skrip
-- yang bergantung pada search_path tidak reproduktif di lingkungan orang lain.
-- -----------------------------------------------------------------------------
SET search_path TO gudang, staging, mart, public;

-- -----------------------------------------------------------------------------
-- Verifikasi. Setelah pemindahan, schema public seharusnya tidak lagi memuat
-- tabel gudang data.
-- -----------------------------------------------------------------------------
SELECT table_schema, COUNT(*) AS jumlah_tabel,
       string_agg(table_name, ', ' ORDER BY table_name) AS daftar
FROM   information_schema.tables
WHERE  table_schema IN ('public', 'staging', 'gudang', 'mart')
  AND  table_type = 'BASE TABLE'
GROUP  BY table_schema
ORDER  BY table_schema;

-- module-05.md baris 270
SET search_path TO gudang, staging, mart, public;

-- module-05.md baris 277
CREATE VIEW mart.v_penjualan_bulanan AS
SELECT dt.tahun, dt.tahun_bulan, dp.kategori, dtk.provinsi,
       SUM(f.kuantitas) AS unit_terjual,
       SUM(f.subtotal)  AS nilai_penjualan
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_tanggal dt  ON dt.tanggal_key = f.tanggal_key
JOIN   gudang.dim_produk  dp  ON dp.produk_key  = f.produk_key
JOIN   gudang.dim_toko    dtk ON dtk.toko_key   = f.toko_key
GROUP  BY 1, 2, 3, 4;

COMMENT ON VIEW mart.v_penjualan_bulanan IS
  'Penjualan per bulan, kategori, dan provinsi. Titik awal Modul 9.';

-- module-05.md baris 524: ddl-fisikal.sql dilewati -- tabel peraga Modul 5 B.3; gudang tetap memakai gudang.fakta_penjualan.

-- module-05.md baris 571: modul-05-fisikal/02-baris-unknown.sql
-- =============================================================================
-- Modul 05 -- Baris unknown pada setiap dimensi
-- Dijalankan pada: nusamart_dw (port 5434), sesudah 01-schema.sql
--
--   Editor SQL Workbench (server dw), atau dari Terminal mata kuliah:
--     psql -p 5434 -d nusamart_dw -f modul-05-fisikal/02-baris-unknown.sql
--
-- Baris fakta yang tidak menemukan pasangan dimensi menunjuk baris ini, BUKAN
-- NULL. Kunci NULL menimbulkan tiga masalah sekaligus:
--
--   1. INNER JOIN ke dimensi membuang baris itu diam-diam, sehingga total
--      penjualan menyusut tanpa jejak;
--   2. constraint NOT NULL tidak dapat dipasang, sehingga kesalahan pemuatan
--      yang sebenarnya tidak lagi terdeteksi;
--   3. pengguna akhir tidak memperoleh keterangan apa pun -- "tidak ada baris"
--      berbeda maknanya dari "pembeli tanpa kartu anggota".
--
-- Klausa OVERRIDING SYSTEM VALUE diperlukan karena surrogate key dimensi
-- memakai GENERATED ALWAYS AS IDENTITY, yang secara asali menolak nilai yang
-- ditentukan sendiri.
-- =============================================================================

SET client_min_messages = warning;

-- -----------------------------------------------------------------------------
-- Label 'Tidak Diketahui' berisi 15 karakter, sedangkan Modul 2 membuat
-- dim_tanggal.nama_hari VARCHAR(10) dan nama_bulan VARCHAR(12). Kedua kolom
-- dilebarkan lebih dahulu; menambah panjang VARCHAR hanya mengubah katalog.
-- View role-playing Modul 3 memakai nama_bulan dan menghalangi ALTER TYPE,
-- sehingga keduanya dibuang lalu dibuat kembali persis seperti semula.
-- -----------------------------------------------------------------------------
DROP VIEW IF EXISTS gudang.dim_tanggal_mulai;
DROP VIEW IF EXISTS gudang.dim_tanggal_selesai;

ALTER TABLE gudang.dim_tanggal
  ALTER COLUMN nama_hari  TYPE VARCHAR(20),
  ALTER COLUMN nama_bulan TYPE VARCHAR(20);

CREATE VIEW gudang.dim_tanggal_mulai AS
  SELECT tanggal_key AS tanggal_mulai_key, tanggal AS tanggal_mulai,
         nama_bulan  AS bulan_mulai,       tahun   AS tahun_mulai
  FROM   gudang.dim_tanggal;

CREATE VIEW gudang.dim_tanggal_selesai AS
  SELECT tanggal_key AS tanggal_selesai_key, tanggal AS tanggal_selesai,
         nama_bulan  AS bulan_selesai,       tahun   AS tahun_selesai
  FROM   gudang.dim_tanggal;

-- -----------------------------------------------------------------------------
-- dim_tanggal -- kuncinya ditetapkan sendiri sejak Modul 2, jadi tanpa
-- OVERRIDING. Kolom tanggal tetap harus terisi karena NOT NULL UNIQUE.
-- -----------------------------------------------------------------------------
INSERT INTO gudang.dim_tanggal (
  tanggal_key, tanggal, hari, nama_hari, minggu_ke, bulan, nama_bulan,
  kuartal, tahun, tahun_bulan, hari_ke_tahun, akhir_pekan)
VALUES (-1, DATE '1900-01-01', 1, 'Tidak Diketahui', 1, 1, 'Tidak Diketahui',
        1, 1900, 190001, 1, FALSE)
ON CONFLICT (tanggal_key) DO NOTHING;

-- -----------------------------------------------------------------------------
-- dim_produk -- sudah SCD-2 sejak Modul 3, jadi baris unknown pun memerlukan
-- rentang berlaku. Rentangnya dibuat selebar mungkin agar pencarian kunci
-- berbasis tanggal selalu menemukannya.
-- -----------------------------------------------------------------------------
INSERT INTO gudang.dim_produk (
  produk_key, produk_id, sku, nama_produk, merek, kategori, sub_kategori,
  satuan, mulai_berlaku, selesai_berlaku, baris_kini, versi)
OVERRIDING SYSTEM VALUE
VALUES (-1, -1, 'TIDAK-DIKETAHUI', 'Tidak Diketahui', 'Tidak Diketahui',
        'Tidak Diketahui', 'Tidak Diketahui', 'Tidak Diketahui',
        DATE '1900-01-01', DATE '9999-12-31', TRUE, 1)
ON CONFLICT DO NOTHING;

-- -----------------------------------------------------------------------------
-- dim_toko
-- -----------------------------------------------------------------------------
INSERT INTO gudang.dim_toko (
  toko_key, toko_id, kode_toko, nama_toko, kota, provinsi, tipe_toko)
OVERRIDING SYSTEM VALUE
VALUES (-1, -1, 'TIDAK-DIKETAHUI', 'Tidak Diketahui', 'Tidak Diketahui',
        'Tidak Diketahui', 'Tidak Diketahui')
ON CONFLICT DO NOTHING;

-- -----------------------------------------------------------------------------
-- dim_transaksi_flag dan dim_promosi
-- -----------------------------------------------------------------------------
INSERT INTO gudang.dim_transaksi_flag (
  flag_key, metode_bayar, status, jenis_pembeli)
OVERRIDING SYSTEM VALUE
VALUES (-1, 'Tidak Diketahui', 'Tidak Diketahui', 'Tidak Diketahui')
ON CONFLICT DO NOTHING;

INSERT INTO gudang.dim_promosi (
  promosi_key, promosi_id, kode_promo, nama_promosi, tipe_promosi,
  tanggal_mulai_key, tanggal_selesai_key)
OVERRIDING SYSTEM VALUE
VALUES (-1, -1, 'TIDAK-DIKETAHUI', 'Tidak Diketahui', 'Tidak Diketahui', -1, -1)
ON CONFLICT DO NOTHING;

-- =============================================================================
-- Mengarahkan kunci NULL ke baris unknown, lalu memasang NOT NULL.
--
-- Urutannya wajib: arahkan dahulu, baru pasang constraint. Membalik urutan
-- membuat ALTER TABLE gagal dengan pesan "column contains null values".
-- =============================================================================
UPDATE gudang.fakta_penjualan SET produk_key  = -1 WHERE produk_key  IS NULL;
UPDATE gudang.fakta_penjualan SET toko_key    = -1 WHERE toko_key    IS NULL;
UPDATE gudang.fakta_penjualan SET tanggal_key = -1 WHERE tanggal_key IS NULL;
UPDATE gudang.fakta_penjualan SET flag_key    = -1 WHERE flag_key    IS NULL;

UPDATE gudang.fakta_persediaan_harian SET produk_key  = -1 WHERE produk_key  IS NULL;
UPDATE gudang.fakta_persediaan_harian SET toko_key    = -1 WHERE toko_key    IS NULL;
UPDATE gudang.fakta_persediaan_harian SET tanggal_key = -1 WHERE tanggal_key IS NULL;

ALTER TABLE gudang.fakta_penjualan
  ALTER COLUMN produk_key  SET NOT NULL,
  ALTER COLUMN toko_key    SET NOT NULL,
  ALTER COLUMN tanggal_key SET NOT NULL,
  ALTER COLUMN flag_key    SET NOT NULL;

-- -----------------------------------------------------------------------------
-- Verifikasi: setiap dimensi memiliki baris unknown, dan berapa banyak baris
-- fakta yang benar-benar memakainya. Angka terakhir ini bukan kegagalan --
-- ia adalah laporan berapa banyak data yang tidak dapat dipetakan, dan wajib
-- dijelaskan pada laporan.
-- -----------------------------------------------------------------------------
SELECT 'dim_tanggal'        AS dimensi,
       COUNT(*) FILTER (WHERE tanggal_key = -1) AS punya_unknown
FROM   gudang.dim_tanggal
UNION ALL
SELECT 'dim_produk',  COUNT(*) FILTER (WHERE produk_key  = -1) FROM gudang.dim_produk
UNION ALL
SELECT 'dim_toko',    COUNT(*) FILTER (WHERE toko_key    = -1) FROM gudang.dim_toko
UNION ALL
SELECT 'dim_promosi', COUNT(*) FILTER (WHERE promosi_key = -1) FROM gudang.dim_promosi
ORDER  BY dimensi;

SELECT COUNT(*) FILTER (WHERE produk_key  = -1) AS produk_tidak_diketahui,
       COUNT(*) FILTER (WHERE toko_key    = -1) AS toko_tidak_diketahui,
       COUNT(*) FILTER (WHERE tanggal_key = -1) AS tanggal_tidak_diketahui,
       COUNT(*)                                 AS total_baris
FROM   gudang.fakta_penjualan;
ANALYZE gudang.dim_tanggal, gudang.dim_produk, gudang.dim_toko, gudang.dim_transaksi_flag, gudang.dim_promosi, gudang.fakta_penjualan, gudang.fakta_persediaan_harian;

-- module-05.md baris 711
CREATE SCHEMA IF NOT EXISTS karantina;

CREATE TABLE karantina.fakta_penjualan_ditolak (
  LIKE gudang.fakta_penjualan,
  alasan        TEXT      NOT NULL,
  ditolak_pada  TIMESTAMP NOT NULL DEFAULT now()
);

COMMENT ON TABLE karantina.fakta_penjualan_ditolak IS
  'Baris fakta yang melanggar CHECK Modul 5. Disimpan, bukan dibuang.';

INSERT INTO karantina.fakta_penjualan_ditolak
SELECT f.*,
       CONCAT_WS('; ',
         CASE WHEN f.kuantitas <= 0    THEN 'kuantitas tidak positif' END,
         CASE WHEN f.harga_satuan <= 0 THEN 'harga satuan tidak positif' END,
         CASE WHEN f.diskon < 0        THEN 'diskon negatif' END,
         CASE WHEN f.diskon > f.kuantitas * f.harga_satuan
                                       THEN 'diskon melebihi nilai baris' END),
       now()
FROM   gudang.fakta_penjualan f
WHERE  f.kuantitas <= 0 OR f.harga_satuan <= 0 OR f.diskon < 0
    OR f.diskon > f.kuantitas * f.harga_satuan;

DELETE FROM gudang.fakta_penjualan f
WHERE  f.kuantitas <= 0 OR f.harga_satuan <= 0 OR f.diskon < 0
    OR f.diskon > f.kuantitas * f.harga_satuan;

SELECT (SELECT COUNT(*) FROM gudang.fakta_penjualan)            AS fakta_bersih,
       (SELECT COUNT(*) FROM karantina.fakta_penjualan_ditolak) AS dikarantina,
       (SELECT COUNT(*) FROM gudang.fakta_penjualan)
       + (SELECT COUNT(*) FROM karantina.fakta_penjualan_ditolak) AS jumlah;
ANALYZE karantina.fakta_penjualan_ditolak, gudang.fakta_penjualan;

-- module-05.md baris 788
ALTER TABLE gudang.fakta_penjualan
  ADD CONSTRAINT ck_kuantitas_positif CHECK (kuantitas > 0),
  ADD CONSTRAINT ck_harga_positif     CHECK (harga_satuan > 0),
  ADD CONSTRAINT ck_diskon_wajar      CHECK (diskon >= 0
                                        AND diskon <= kuantitas * harga_satuan);

SELECT conname AS nama, pg_get_constraintdef(oid) AS definisi
FROM   pg_constraint
WHERE  conrelid = 'gudang.fakta_penjualan'::regclass AND contype = 'c'
ORDER  BY conname;

-- module-05.md baris 939: uji-indeks.sql dilewati -- hanya EXPLAIN.

-- module-05.md baris 1031
SET client_min_messages = error;
CREATE INDEX ix_fakta_penjualan_tanggal
  ON gudang.fakta_penjualan (tanggal_key);

CREATE INDEX ix_fakta_penjualan_toko_tanggal
  ON gudang.fakta_penjualan (toko_key, tanggal_key);

-- Tanpa nama tabel: seluruh tabel basis data, termasuk setiap tabel gudang.
ANALYZE;
SET client_min_messages = warning;
