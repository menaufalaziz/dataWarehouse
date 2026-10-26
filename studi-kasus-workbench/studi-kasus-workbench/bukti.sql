-- =============================================================================
-- Studi Kasus Workbench -- Berkas Pembuktian (bukti.sql)
-- Kelompok: K5 (Pemeriksaan Checkpoint)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Tahap 2: Uji Grain
-- Periksa bahwa jumlah baris fakta sama dengan kejadian di sumber (selisih = 0).
-- -----------------------------------------------------------------------------
-- @dw
SELECT (SELECT COUNT(*) FROM gudang.fakta_checkpoint) AS baris_fakta,
       (SELECT COUNT(*) FROM sumber.checkpoint_runs)  AS kejadian_sumber,
       (SELECT COUNT(*) FROM gudang.fakta_checkpoint) - (SELECT COUNT(*) FROM sumber.checkpoint_runs) AS selisih;

/*
Hasil eksekusi:
 baris_fakta | kejadian_sumber | selisih 
-------------+-----------------+---------
           0 |               0 |       0
(1 row)
*/

-- -----------------------------------------------------------------------------
-- Tahap 3: Empat Diagnostik Versi Keanggotaan (SCD Type 2)
-- Empat angka diagnostik (kini_ganda, tanpa_baris_kini, celah, irisan) harus 0.
-- -----------------------------------------------------------------------------
-- @dw
SELECT
  (SELECT COUNT(*) FROM (SELECT member_id FROM gudang.dim_keanggotaan WHERE baris_kini
                         GROUP BY 1 HAVING COUNT(*) > 1) t) AS kini_ganda,
  (SELECT COUNT(*) FROM (SELECT member_id FROM gudang.dim_keanggotaan
                         GROUP BY 1 HAVING COUNT(*) FILTER (WHERE baris_kini) = 0) t) AS tanpa_baris_kini,
  COUNT(*) FILTER (WHERE selesai_berlaku < berikutnya) AS celah,
  COUNT(*) FILTER (WHERE selesai_berlaku > berikutnya) AS irisan
FROM (SELECT selesai_berlaku,
             LEAD(mulai_berlaku) OVER (PARTITION BY member_id ORDER BY mulai_berlaku) AS berikutnya
      FROM gudang.dim_keanggotaan) t
WHERE berikutnya IS NOT NULL;

/*
Hasil eksekusi:
 kini_ganda | tanpa_baris_kini | celah | irisan 
------------+------------------+-------+--------
          0 |                0 |     0 |      0
(1 row)
*/

-- -----------------------------------------------------------------------------
-- Tahap 4: Pemeriksaan Komentar Grain dan Kunci Asing (Periksa Sendiri)
-- Memastikan kalimat grain ada di komentar tabel dan tidak ada kunci asing bernilai NULL.
-- -----------------------------------------------------------------------------
-- @dw
SELECT c.relname AS tabel_fakta,
       obj_description(c.oid, 'pg_class') AS kalimat_grain,
       (SELECT COUNT(*) FROM information_schema.columns k
        WHERE k.table_schema = 'gudang' AND k.table_name = c.relname
          AND k.column_name LIKE '%\_key' AND k.is_nullable = 'YES') AS kunci_boleh_kosong
FROM   pg_class c
WHERE  c.relnamespace = 'gudang'::regnamespace
  AND  c.relkind = 'r' AND c.relname = 'fakta_checkpoint';

/*
Hasil eksekusi:
   tabel_fakta    |                                                    kalimat_grain                                                     | kunci_boleh_kosong 
------------------+----------------------------------------------------------------------------------------------------------------------+--------------------
 fakta_checkpoint | Grain: satu kali eksekusi pemeriksaan checkpoint oleh satu mahasiswa untuk satu modul praktikum pada waktu tertentu. |                  0
(1 row)
*/

-- -----------------------------------------------------------------------------
-- Tahap 4: Query Drill-Across (Menyandingkan Fakta Checkpoint & Fakta Pengumpulan)
-- -----------------------------------------------------------------------------
-- @dw
WITH ringkasan_checkpoint AS (
  SELECT mahasiswa_key,
         modul_key,
         SUM(jumlah_eksekusi) AS total_uji_checkpoint,
         SUM(lulus)           AS total_checkpoint_lulus
  FROM   gudang.fakta_checkpoint
  GROUP  BY mahasiswa_key, modul_key
), ringkasan_pengumpulan AS (
  SELECT fp.mahasiswa_key,
         dm.modul_key,
         COUNT(fp.attempt_id) AS total_kiriman_tugas,
         ROUND(AVG(fp.nilai) FILTER (WHERE fp.kiriman_final = 1), 1) AS rerata_nilai
  FROM   gudang.fakta_pengumpulan fp
  JOIN   gudang.dim_tugas dt ON dt.tugas_key = fp.tugas_key
  JOIN   gudang.dim_modul dm ON dm.judul_modul = dt.modul
  GROUP  BY fp.mahasiswa_key, dm.modul_key
)
SELECT m.user_id,
       md.judul_modul,
       COALESCE(rc.total_uji_checkpoint, 0) AS total_uji_checkpoint,
       COALESCE(rc.total_checkpoint_lulus, 0) AS total_checkpoint_lulus,
       COALESCE(rp.total_kiriman_tugas, 0)   AS total_kiriman_tugas,
       rp.rerata_nilai
FROM   gudang.dim_mahasiswa m
CROSS  JOIN gudang.dim_modul md
LEFT   JOIN ringkasan_checkpoint rc 
       ON rc.mahasiswa_key = m.mahasiswa_key AND rc.modul_key = md.modul_key
LEFT   JOIN ringkasan_pengumpulan rp 
       ON rp.mahasiswa_key = m.mahasiswa_key AND rp.modul_key = md.modul_key
WHERE  rc.total_uji_checkpoint IS NOT NULL OR rp.total_kiriman_tugas IS NOT NULL
ORDER  BY 1, 2
LIMIT  10;

/*
Hasil eksekusi:
 user_id |              judul_modul               | total_uji_checkpoint | total_checkpoint_lulus | total_kiriman_tugas | rerata_nilai 
---------+----------------------------------------+----------------------+------------------------+---------------------+--------------
 MHS-001 | Optimizer dan Strategi Pelatihan       |                    0 |                      0 |                   5 |             
 MHS-001 | Regularisasi dan Hyperparameter Tuning |                    0 |                      0 |                   1 |             
 MHS-002 | Optimizer dan Strategi Pelatihan       |                    0 |                      0 |                   2 |             
 MHS-002 | Regularisasi dan Hyperparameter Tuning |                    0 |                      0 |                   2 |             
 MHS-003 | Eksplorasi Data untuk Deteksi Anomali  |                    0 |                      0 |                   3 |         87.0
 MHS-003 | Penanganan Missing Data                |                    0 |                      0 |                   2 |         91.0
 MHS-003 | Penanganan Noise dan Outlier           |                    0 |                      0 |                   1 |             
 MHS-004 | Optimizer dan Strategi Pelatihan       |                    0 |                      0 |                   1 |             
 MHS-004 | Regularisasi dan Hyperparameter Tuning |                    0 |                      0 |                   1 |             
 MHS-005 | Optimizer dan Strategi Pelatihan       |                    0 |                      0 |                   3 |             
(10 rows)
*/

-- -----------------------------------------------------------------------------
-- Tahap 5: Periksa Sendiri (Daftar Constraint pada Tabel Fakta)
-- Memastikan tabel fakta memiliki Primary Key, Foreign Key ke setiap dimensi,
-- dan Check Constraint bernama yang diawali 'ck_'.
-- -----------------------------------------------------------------------------
-- @dw
SELECT conrelid::regclass AS tabel, conname AS nama_constraint,
       CASE contype WHEN 'p' THEN 'primary key' WHEN 'f' THEN 'foreign key'
                    WHEN 'u' THEN 'unique' WHEN 'c' THEN 'check' WHEN 'x' THEN 'exclusion' END AS jenis
FROM   pg_constraint
WHERE  connamespace = 'gudang'::regnamespace
  AND  conrelid::regclass::TEXT = 'gudang.fakta_checkpoint'
ORDER  BY 1, 3, 2;

/*
Hasil eksekusi:
          tabel          |      nama_constraint      |    jenis    
-------------------------+---------------------------+-------------
 gudang.fakta_checkpoint | ck_checkpoint_durasi      | check
 gudang.fakta_checkpoint | ck_checkpoint_jumlah      | check
 gudang.fakta_checkpoint | ck_checkpoint_penanda     | check
 gudang.fakta_checkpoint | fk_checkpoint_keanggotaan | foreign key
 gudang.fakta_checkpoint | fk_checkpoint_mahasiswa   | foreign key
 gudang.fakta_checkpoint | fk_checkpoint_modul       | foreign key
 gudang.fakta_checkpoint | fk_checkpoint_tanggal     | foreign key
 gudang.fakta_checkpoint | pk_fakta_checkpoint       | primary key
 gudang.fakta_checkpoint | uq_fakta_checkpoint_run   | unique
(9 rows)
*/

-- -----------------------------------------------------------------------------
-- Tahap 6: Tiga Kueri Representatif (Baseline / Keadaan Awal)
-- -----------------------------------------------------------------------------

-- Q1 (Dosen / Dashboard): Agregasi mingguan aktivitas checkpoint per modul
-- @dw
EXPLAIN (ANALYZE, BUFFERS)
SELECT dt.minggu_kuliah, dm.judul_modul,
       SUM(f.jumlah_eksekusi) AS total_eksekusi,
       SUM(f.lulus) AS total_lulus,
       SUM(f.gagal) AS total_gagal
FROM   gudang.fakta_checkpoint f
JOIN   gudang.dim_tanggal dt ON dt.tanggal_key = f.tanggal_key
JOIN   gudang.dim_modul dm ON dm.modul_key = f.modul_key
GROUP  BY 1, 2;

/*
Hasil eksekusi Q1 (Keadaan Awal):
                                                                QUERY PLAN                                                                 
-------------------------------------------------------------------------------------------------------------------------------------------
 GroupAggregate  (cost=9.75..9.78 rows=1 width=63) (actual time=0.084..0.087 rows=0 loops=1)
   Group Key: dt.minggu_kuliah, dm.judul_modul
   Buffers: shared hit=6
   ->  Sort  (cost=9.75..9.75 rows=1 width=45) (actual time=0.083..0.086 rows=0 loops=1)
         Sort Key: dt.minggu_kuliah, dm.judul_modul
         Sort Method: quicksort  Memory: 25kB
         Buffers: shared hit=6
         ->  Nested Loop  (cost=0.29..9.74 rows=1 width=45) (actual time=0.035..0.038 rows=0 loops=1)
               ->  Hash Join  (cost=0.01..1.44 rows=1 width=47) (actual time=0.035..0.037 rows=0 loops=1)
                     Hash Cond: (dm.modul_key = f.modul_key)
                     ->  Seq Scan on dim_modul dm  (cost=0.00..1.30 rows=30 width=41) (never executed)
                     ->  Hash  (cost=0.00..0.00 rows=1 width=14) (actual time=0.020..0.020 rows=0 loops=1)
                           Buckets: 1024  Batches: 1  Memory Usage: 8kB
                           ->  Seq Scan on fakta_checkpoint f  (cost=0.00..0.00 rows=1 width=14) (actual time=0.019..0.019 rows=0 loops=1)
               ->  Index Scan using pk_dim_tanggal on dim_tanggal dt  (cost=0.28..8.30 rows=1 width=6) (never executed)
                     Index Cond: (tanggal_key = f.tanggal_key)
(20 rows)
Total buffer shared hit: 6
*/

-- Q2 (Mahasiswa): Riwayat eksekusi checkpoint individu
-- @dw
EXPLAIN (ANALYZE, BUFFERS)
SELECT f.waktu_eksekusi, dm.judul_modul, f.status, f.durasi_detik
FROM   gudang.fakta_checkpoint f
JOIN   gudang.dim_mahasiswa m ON m.mahasiswa_key = f.mahasiswa_key
JOIN   gudang.dim_modul dm ON dm.modul_key = f.modul_key
WHERE  m.user_id = 'MHS-001'
ORDER  BY f.waktu_eksekusi DESC;

/*
Hasil eksekusi Q2 (Keadaan Awal):
                                                              QUERY PLAN                                                              
--------------------------------------------------------------------------------------------------------------------------------------
 Sort  (cost=6.63..6.64 rows=1 width=137) (actual time=0.044..0.045 rows=0 loops=1)
   Sort Key: f.waktu_eksekusi DESC
   Sort Method: quicksort  Memory: 25kB
   Buffers: shared hit=3
   ->  Nested Loop  (cost=0.01..6.62 rows=1 width=137) (actual time=0.029..0.030 rows=0 loops=1)
         Join Filter: (f.mahasiswa_key = m.mahasiswa_key)
         ->  Hash Join  (cost=0.01..1.44 rows=1 width=141) (actual time=0.029..0.029 rows=0 loops=1)
               Hash Cond: (dm.modul_key = f.modul_key)
               ->  Seq Scan on dim_modul dm  (cost=0.00..1.30 rows=30 width=41) (never executed)
               ->  Hash  (cost=0.00..0.00 rows=1 width=108) (actual time=0.008..0.008 rows=0 loops=1)
                     Buckets: 1024  Batches: 1  Memory Usage: 8kB
                     ->  Seq Scan on fakta_checkpoint f  (cost=0.00..0.00 rows=1 width=108) (actual time=0.007..0.007 rows=0 loops=1)
         ->  Seq Scan on dim_mahasiswa m  (cost=0.00..5.18 rows=1 width=4) (never executed)
               Filter: (user_id = 'MHS-001'::text)
(18 rows)
Total buffer shared hit: 3
*/

-- Q3 (Asisten / Auditor): Lookup rincian eksekusi berdasarkan run_id tunggal
-- @dw
EXPLAIN (ANALYZE, BUFFERS)
SELECT f.run_id, m.user_id, dm.judul_modul, f.status, f.durasi_detik, f.waktu_eksekusi
FROM   gudang.fakta_checkpoint f
JOIN   gudang.dim_mahasiswa m ON m.mahasiswa_key = f.mahasiswa_key
JOIN   gudang.dim_modul dm ON dm.modul_key = f.modul_key
WHERE  f.run_id = '0006ac77-690d-42f7-8133-fd49b75c52a9';

/*
Hasil eksekusi Q3 (Keadaan Awal):
                                                              QUERY PLAN                                                              
--------------------------------------------------------------------------------------------------------------------------------------
 Hash Join  (cost=5.24..6.67 rows=1 width=177) (actual time=0.025..0.026 rows=0 loops=1)
   Hash Cond: (dm.modul_key = f.modul_key)
   Buffers: shared hit=1
   ->  Seq Scan on dim_modul dm  (cost=0.00..1.30 rows=30 width=41) (actual time=0.014..0.014 rows=1 loops=1)
         Buffers: shared hit=1
   ->  Hash  (cost=5.23..5.23 rows=1 width=144) (actual time=0.006..0.007 rows=0 loops=1)
         Buckets: 1024  Batches: 1  Memory Usage: 8kB
         ->  Hash Join  (cost=0.01..5.23 rows=1 width=144) (actual time=0.006..0.006 rows=0 loops=1)
               Hash Cond: (m.mahasiswa_key = f.mahasiswa_key)
               ->  Seq Scan on dim_mahasiswa m  (cost=0.00..4.54 rows=254 width=12) (never executed)
               ->  Hash  (cost=0.00..0.00 rows=1 width=140) (actual time=0.003..0.003 rows=0 loops=1)
                     Buckets: 1024  Batches: 1  Memory Usage: 8kB
                     ->  Seq Scan on fakta_checkpoint f  (cost=0.00..0.00 rows=1 width=140) (actual time=0.003..0.003 rows=0 loops=1)
                           Filter: (run_id = '0006ac77-690d-42f7-8133-fd49b75c52a9'::text)
(18 rows)
Total buffer shared hit: 1
*/

-- -----------------------------------------------------------------------------
-- Tahap 6: Kueri Teroptimasi menggunakan Tabel Agregat mart.agg_checkpoint_mingguan
-- -----------------------------------------------------------------------------
-- @dw
EXPLAIN (ANALYZE, BUFFERS)
SELECT minggu_kuliah, judul_modul, total_eksekusi, total_lulus, total_gagal
FROM   mart.agg_checkpoint_mingguan;

/*
Hasil eksekusi Q1 Teroptimasi:
                                                    QUERY PLAN                                                     
-------------------------------------------------------------------------------------------------------------------
 Seq Scan on agg_checkpoint_mingguan  (cost=0.00..0.00 rows=1 width=444) (actual time=0.022..0.022 rows=0 loops=1)
(5 rows)
Total buffer shared hit: 0
*/

-- -----------------------------------------------------------------------------
-- Tahap 6: Periksa Sendiri (Rekonsiliasi Integritas Agregasi)
-- Memastikan total metrik agregat sama persis dengan tabel fakta dasar (selisih = 0).
-- -----------------------------------------------------------------------------
-- @dw
SELECT (SELECT COALESCE(SUM(total_eksekusi), 0) FROM mart.agg_checkpoint_mingguan) AS sum_agg,
       (SELECT COALESCE(SUM(jumlah_eksekusi), 0) FROM gudang.fakta_checkpoint)     AS sum_fakta,
       (SELECT COALESCE(SUM(total_eksekusi), 0) FROM mart.agg_checkpoint_mingguan) -
       (SELECT COALESCE(SUM(jumlah_eksekusi), 0) FROM gudang.fakta_checkpoint)    AS selisih;

/*
Hasil eksekusi:
 sum_agg | sum_fakta | selisih 
---------+-----------+---------
       0 |         0 |       0
(1 row)
*/
