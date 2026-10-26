-- =============================================================================
-- Studi Kasus Workbench -- Muat Gudang Data (Kelompok K5: Pemeriksaan Checkpoint)
-- Dijalankan pada: workbench_dw (server dw)
-- =============================================================================

SET client_min_messages = warning;

-- -----------------------------------------------------------------------------
-- 1. Muat Dimensi Mahasiswa
-- -----------------------------------------------------------------------------
TRUNCATE TABLE gudang.dim_mahasiswa RESTART IDENTITY CASCADE;

INSERT INTO gudang.dim_mahasiswa (user_id, peran, status_akun, akun_dibuat)
SELECT u.id, u.role, u.account_status, u.created_at::DATE
FROM   sumber.users u
WHERE  u.id IN (SELECT user_id FROM sumber.kelas_members);

-- -----------------------------------------------------------------------------
-- 2. Muat Dimensi Modul Praktikum
-- -----------------------------------------------------------------------------
TRUNCATE TABLE gudang.dim_modul RESTART IDENTITY CASCADE;

INSERT INTO gudang.dim_modul (
  module_id, course_id, judul_modul, urutan_modul, cpmk, mata_kuliah, kode_mk
)
SELECT m.id, m.course_id, m.title, m.sort_order, m.cpmk, c.name, c.code
FROM   sumber.course_modules m
JOIN   sumber.courses c ON c.id = m.course_id;

-- -----------------------------------------------------------------------------
-- 3. Muat Dimensi Tugas (Dimensi bersama)
-- -----------------------------------------------------------------------------
TRUNCATE TABLE gudang.dim_tugas RESTART IDENTITY CASCADE;

INSERT INTO gudang.dim_tugas (
  assignment_id, judul_tugas, jenis_tugas, tenggat_bawaan,
  modul, urutan_modul, mata_kuliah, kode_mk
)
SELECT a.id, a.title, a.kind, a.due_at::TIMESTAMPTZ,
       m.title, m.sort_order, c.name, c.code
FROM   sumber.assignments a
JOIN   sumber.courses c        ON c.id = a.course_id
LEFT JOIN sumber.course_modules m ON m.course_id = a.course_id AND m.id = a.module_id;

-- -----------------------------------------------------------------------------
-- 4. Muat Dimensi Keanggotaan (Tahap 3: SCD Type 2)
-- -----------------------------------------------------------------------------
TRUNCATE TABLE gudang.dim_keanggotaan RESTART IDENTITY CASCADE;

-- Baris bawaan (kunci 0) untuk mahasiswa yang tidak terdaftar di Kelas
INSERT INTO gudang.dim_keanggotaan (
  keanggotaan_key, member_id, user_id, kelas_id, course_id, nama_kelas,
  grup, status_anggota, tanggal_gabung, mulai_berlaku, selesai_berlaku, baris_kini, versi
) VALUES (
  0, '(tidak terdaftar)', '(tidak terdaftar)', '(tidak terdaftar)', '(tidak terdaftar)',
  '(tidak terdaftar)', '(tanpa grup)', '(tidak terdaftar)', DATE '1970-01-01',
  DATE '1970-01-01', DATE '9999-12-31', TRUE, 0
);

-- Versi 1 dari sumber
INSERT INTO gudang.dim_keanggotaan (
  member_id, user_id, kelas_id, course_id, nama_kelas, grup,
  status_anggota, tanggal_gabung, mulai_berlaku, selesai_berlaku, baris_kini, versi
)
SELECT m.id, m.user_id, m.kelas_id, k.course_id, k.title,
       COALESCE(g.display_name, '(tanpa grup)'),
       m.state, m.joined_at::DATE,
       COALESCE(m.joined_at::DATE, m.created_at::DATE),
       DATE '9999-12-31', TRUE, 1
FROM   sumber.kelas_members m
JOIN   sumber.kelas k ON k.id = m.kelas_id
LEFT JOIN sumber.kelas_groups g ON g.kelas_id = m.kelas_id AND g.id = m.group_id;

-- Simulasi perpindahan grup untuk latihan SCD Type 2
DROP TABLE IF EXISTS gudang.staging_keanggotaan_perubahan;

CREATE TABLE gudang.staging_keanggotaan_perubahan (
  member_id      TEXT         NOT NULL,
  grup           VARCHAR(100) NOT NULL,
  status_anggota VARCHAR(30)  NOT NULL,
  berlaku_sejak  DATE         NOT NULL,
  catatan        TEXT
);

WITH kirim AS (
  SELECT s.student_user_id, s.course_id,
         (s.submitted_at::TIMESTAMPTZ AT TIME ZONE 'Asia/Jakarta')::DATE AS tgl
  FROM   sumber.submission_attempts s
  WHERE  s.submitted_at IS NOT NULL
), tengah AS (
  SELECT PERCENTILE_DISC(0.5) WITHIN GROUP (ORDER BY tgl) AS tgl FROM kirim
), calon AS (
  SELECT d.member_id, d.kelas_id, d.grup, COUNT(*) AS kiriman
  FROM   gudang.dim_keanggotaan d
  JOIN   kirim k ON k.student_user_id = d.user_id AND k.course_id = d.course_id
  CROSS  JOIN tengah t
  WHERE  d.versi = 1 AND d.keanggotaan_key <> 0
  GROUP  BY d.member_id, d.kelas_id, d.grup, t.tgl
  HAVING COUNT(*) FILTER (WHERE k.tgl <  t.tgl) > 0
     AND COUNT(*) FILTER (WHERE k.tgl >= t.tgl) > 0
), terpilih AS (
  SELECT * FROM calon ORDER BY kiriman DESC, member_id LIMIT 3
)
INSERT INTO gudang.staging_keanggotaan_perubahan
SELECT t.member_id,
       (SELECT g.display_name FROM sumber.kelas_groups g
        WHERE  g.kelas_id = t.kelas_id AND g.display_name <> t.grup
        ORDER  BY g.display_name LIMIT 1),
       'terdaftar', (SELECT tgl FROM tengah), 'SIMULASI: pindah grup untuk latihan SCD Type 2'
FROM   terpilih t
WHERE  EXISTS (SELECT 1 FROM sumber.kelas_groups g
               WHERE g.kelas_id = t.kelas_id AND g.display_name <> t.grup);

-- Mekanisme SCD Type 2: tutup versi lama dan sisipkan versi baru
WITH ditutup AS (
  UPDATE gudang.dim_keanggotaan d
  SET    selesai_berlaku = p.berlaku_sejak,
         baris_kini      = FALSE
  FROM   gudang.staging_keanggotaan_perubahan p
  WHERE  d.member_id = p.member_id
    AND  d.baris_kini
  RETURNING d.member_id, d.user_id, d.kelas_id, d.course_id, d.nama_kelas, d.tanggal_gabung,
            d.versi, p.grup AS grup_baru, p.status_anggota AS status_baru, p.berlaku_sejak
)
INSERT INTO gudang.dim_keanggotaan (
  member_id, user_id, kelas_id, course_id, nama_kelas, grup,
  status_anggota, tanggal_gabung, mulai_berlaku, baris_kini, versi
)
SELECT member_id, user_id, kelas_id, course_id, nama_kelas, grup_baru,
       status_baru, tanggal_gabung, berlaku_sejak, TRUE, versi + 1
FROM   ditutup;


-- 4.5. Muat Tabel Contoh
INSERT INTO gudang.dim_status_kiriman (status_kiriman, status_tinjauan, ketepatan)
SELECT DISTINCT status, review_status,
       CASE WHEN late = 1 THEN 'terlambat' ELSE 'tepat waktu' END
FROM   sumber.submission_attempts
WHERE  submitted_at IS NOT NULL;

TRUNCATE TABLE gudang.fakta_pengumpulan CASCADE;
INSERT INTO gudang.fakta_pengumpulan (
  tanggal_kirim_key, mahasiswa_key, tugas_key, keanggotaan_key, status_key,
  nomor_percobaan, attempt_id, waktu_kirim, kiriman_final, terlambat, nilai)
SELECT dt.tanggal_key, dm.mahasiswa_key, dg.tugas_key,
       COALESCE(ka.keanggotaan_key, 0),
       ds.status_key,
       s.attempt_number, s.id, s.submitted_at::TIMESTAMPTZ,
       (s.status = 'submitted')::INT, s.late, s.grade_score::NUMERIC(5,1)
FROM   sumber.submission_attempts s
JOIN   gudang.dim_tanggal   dt ON dt.tanggal =
         (s.submitted_at::TIMESTAMPTZ AT TIME ZONE 'Asia/Jakarta')::DATE
JOIN   gudang.dim_mahasiswa dm ON dm.user_id       = s.student_user_id
JOIN   gudang.dim_tugas     dg ON dg.assignment_id = s.assignment_id
JOIN   gudang.dim_status_kiriman ds
       ON  ds.status_kiriman  = s.status
       AND ds.status_tinjauan = s.review_status
       AND ds.ketepatan       = CASE WHEN s.late = 1 THEN 'terlambat' ELSE 'tepat waktu' END
-- LATERAL JOIN untuk SCD Type 2
LEFT JOIN LATERAL (
  SELECT k.keanggotaan_key
  FROM   gudang.dim_keanggotaan k
  WHERE  k.user_id   = s.student_user_id
    AND  k.course_id = s.course_id
    AND  dt.tanggal >= k.mulai_berlaku
    AND  dt.tanggal <  k.selesai_berlaku
  ORDER  BY k.tanggal_gabung DESC NULLS LAST, k.keanggotaan_key
  LIMIT  1) ka ON TRUE
WHERE  s.submitted_at IS NOT NULL;


-- -----------------------------------------------------------------------------
-- 5. Muat Tabel Fakta Pemeriksaan Checkpoint (dengan SCD Type 2)
-- -----------------------------------------------------------------------------
TRUNCATE TABLE gudang.fakta_checkpoint CASCADE;

INSERT INTO gudang.fakta_checkpoint (
  tanggal_key, mahasiswa_key, modul_key, keanggotaan_key, run_id, attempt_id,
  status, waktu_eksekusi, jumlah_eksekusi, lulus, gagal, durasi_detik
)
SELECT dt.tanggal_key,
       dm.mahasiswa_key,
       dmod.modul_key,
       COALESCE(ka.keanggotaan_key, 0) AS keanggotaan_key,
       cr.id,
       cr.attempt_id::UUID,
       cr.status,
       cr.created_at::TIMESTAMPTZ,
       1 AS jumlah_eksekusi,
       CASE WHEN LOWER(cr.status) IN ('passed', 'success', 'lulus') THEN 1 ELSE 0 END AS lulus,
       CASE WHEN LOWER(cr.status) IN ('failed', 'failure', 'error', 'gagal') THEN 1 ELSE 0 END AS gagal,
       ROUND((cr.duration_ms::NUMERIC / 1000.0), 2) AS durasi_detik
FROM   sumber.checkpoint_runs cr
JOIN   gudang.dim_tanggal dt ON dt.tanggal = (cr.created_at::TIMESTAMPTZ AT TIME ZONE 'Asia/Jakarta')::DATE
JOIN   gudang.dim_mahasiswa dm ON dm.user_id = cr.user_id
JOIN   gudang.dim_modul dmod ON dmod.course_id = cr.course_id AND dmod.module_id = cr.module_id
-- Versi keanggotaan yang berlaku pada TANGGAL EKSEKUSI CHECKPOINT (SCD Type 2)
LEFT JOIN LATERAL (
  SELECT k.keanggotaan_key
  FROM   gudang.dim_keanggotaan k
  WHERE  k.user_id    = cr.user_id
    AND  k.course_id  = cr.course_id
    AND  dt.tanggal  >= k.mulai_berlaku
    AND  dt.tanggal  <  k.selesai_berlaku
  ORDER  BY k.tanggal_gabung DESC NULLS LAST, k.keanggotaan_key
  LIMIT  1
) ka ON TRUE;

-- -----------------------------------------------------------------------------
-- 6. Muat Tabel Agregat (Data Mart - Tahap 6)
-- -----------------------------------------------------------------------------
TRUNCATE TABLE mart.agg_checkpoint_mingguan;

INSERT INTO mart.agg_checkpoint_mingguan (
  minggu_kuliah, modul_key, judul_modul, total_eksekusi, total_lulus, total_gagal
)
SELECT dt.minggu_kuliah,
       dm.modul_key,
       dm.judul_modul,
       SUM(f.jumlah_eksekusi) AS total_eksekusi,
       SUM(f.lulus)           AS total_lulus,
       SUM(f.gagal)           AS total_gagal
FROM   gudang.fakta_checkpoint f
JOIN   gudang.dim_tanggal dt ON dt.tanggal_key = f.tanggal_key
JOIN   gudang.dim_modul dm   ON dm.modul_key = f.modul_key
GROUP  BY dt.minggu_kuliah, dm.modul_key, dm.judul_modul;

-- Analisis tabel setelah dimuat
ANALYZE gudang.dim_mahasiswa;
ANALYZE gudang.dim_modul;
ANALYZE gudang.dim_tugas;
ANALYZE gudang.dim_keanggotaan;
ANALYZE gudang.fakta_checkpoint;
ANALYZE mart.agg_checkpoint_mingguan;
