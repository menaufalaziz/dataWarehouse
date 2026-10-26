-- =============================================================================
-- Studi Kasus Workbench -- Dimensi tanggal dengan kalender akademik
-- Dijalankan pada: workbench_dw (server dw), editor SQL Workbench atau Terminal
--
-- Dimensi ini dipakai SEMUA kelompok dan tidak boleh diubah isinya, supaya
-- "minggu kuliah ke-5" berarti sama di setiap gudang (conformed dimension).
-- Baris berkunci 0 adalah baris bawaan untuk "belum terjadi".
-- =============================================================================
SET client_min_messages = warning;
CREATE SCHEMA IF NOT EXISTS gudang;
DROP TABLE IF EXISTS gudang.dim_tanggal CASCADE;

CREATE TABLE gudang.dim_tanggal (
  tanggal_key       INTEGER     NOT NULL,              -- YYYYMMDD; 0 = belum terjadi
  tanggal           DATE        NOT NULL,
  hari              SMALLINT    NOT NULL,
  nama_hari         VARCHAR(10) NOT NULL,
  minggu_iso        SMALLINT    NOT NULL,
  bulan             SMALLINT    NOT NULL,
  nama_bulan        VARCHAR(12) NOT NULL,
  tahun             SMALLINT    NOT NULL,
  tahun_bulan       INTEGER     NOT NULL,              -- YYYYMM
  akhir_pekan       BOOLEAN     NOT NULL,
  -- kalender akademik: tidak dapat dihitung dari tipe DATE
  periode_akademik  VARCHAR(60) NOT NULL DEFAULT 'Di luar semester',
  minggu_kuliah     SMALLINT    NOT NULL DEFAULT 0,    -- 1 = minggu pertama; 0 = di luar semester
  CONSTRAINT pk_dim_tanggal PRIMARY KEY (tanggal_key),
  CONSTRAINT uq_dim_tanggal_tanggal UNIQUE (tanggal)
);
COMMENT ON TABLE gudang.dim_tanggal IS
  'Satu baris per hari kalender, 2024 sampai 2030, ditambah baris bawaan berkunci 0.';

INSERT INTO gudang.dim_tanggal (tanggal_key, tanggal, hari, nama_hari, minggu_iso, bulan,
                                nama_bulan, tahun, tahun_bulan, akhir_pekan)
SELECT TO_CHAR(d, 'YYYYMMDD')::INTEGER, d::DATE,
       EXTRACT(DAY FROM d),
       (ARRAY['Senin','Selasa','Rabu','Kamis','Jumat','Sabtu','Minggu'])[EXTRACT(ISODOW FROM d)::INT],
       EXTRACT(WEEK FROM d), EXTRACT(MONTH FROM d),
       (ARRAY['Januari','Februari','Maret','April','Mei','Juni','Juli','Agustus',
              'September','Oktober','November','Desember'])[EXTRACT(MONTH FROM d)::INT],
       EXTRACT(YEAR FROM d), TO_CHAR(d, 'YYYYMM')::INTEGER,
       EXTRACT(ISODOW FROM d) IN (6, 7)
FROM   generate_series(DATE '2024-01-01', DATE '2030-12-31', INTERVAL '1 day') d;

-- Kalender akademik dari tabel periode di sumber.
UPDATE gudang.dim_tanggal t
SET    periode_akademik = p.name,
       minggu_kuliah    = (t.tanggal - p.starts_on::DATE) / 7 + 1
FROM   sumber.academic_periods p
WHERE  t.tanggal BETWEEN p.starts_on::DATE AND p.ends_on::DATE;

-- Baris bawaan: dipakai fakta untuk tonggak yang belum terjadi (belum dinilai, belum dirilis).
INSERT INTO gudang.dim_tanggal (tanggal_key, tanggal, hari, nama_hari, minggu_iso, bulan,
                                nama_bulan, tahun, tahun_bulan, akhir_pekan, periode_akademik)
VALUES (0, DATE '9999-12-31', 0, '(belum)', 0, 0, '(belum)', 9999, 0, FALSE, '(belum terjadi)');

ANALYZE gudang.dim_tanggal;

SELECT COUNT(*) AS baris, MIN(tanggal) AS awal,
       MAX(tanggal) FILTER (WHERE tanggal_key <> 0) AS akhir,
       COUNT(*) FILTER (WHERE minggu_kuliah > 0) AS hari_dalam_semester
FROM   gudang.dim_tanggal;
