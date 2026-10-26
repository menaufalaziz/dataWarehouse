-- =============================================================================
-- Studi Kasus Workbench -- SIMULASI perpindahan grup (bahan latihan SCD Type 2)
-- Dijalankan pada: workbench_dw (server dw), sesudah gudang.dim_keanggotaan dibuat
--
-- Workbench hanya menyimpan grup seorang anggota SAAT INI. Riwayat perpindahan
-- tidak ada di sumber. Supaya mekanisme SCD Type 2 dapat dilatih, skrip ini
-- MENGARANG perpindahan untuk paling banyak tiga anggota. Angka yang lahir dari
-- perpindahan ini bukan kenyataan Kelas; sebutkan itu di portofolio Anda.
--
-- Skrip ini hanya membuat tabel perubahan. Memuatnya ke dimensi adalah
-- pekerjaan Anda (Tahap 3 naskah).
-- =============================================================================
SET client_min_messages = warning;
DROP TABLE IF EXISTS gudang.staging_keanggotaan_perubahan;

CREATE TABLE gudang.staging_keanggotaan_perubahan (
  member_id      TEXT         NOT NULL,
  grup           VARCHAR(100) NOT NULL,
  status_anggota VARCHAR(30)  NOT NULL,
  berlaku_sejak  DATE         NOT NULL,
  catatan        TEXT
);

-- Tanggal pindah = tanggal tengah seluruh kiriman, supaya ada kiriman sebelum
-- dan sesudahnya. Yang dipilih: anggota dengan kiriman di kedua sisi tanggal itu,
-- di Kelas yang punya lebih dari satu grup.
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

SELECT p.member_id, d.user_id, d.grup AS grup_lama, p.grup AS grup_baru, p.berlaku_sejak, p.catatan
FROM   gudang.staging_keanggotaan_perubahan p
JOIN   gudang.dim_keanggotaan d ON d.member_id = p.member_id AND d.versi = 1
ORDER  BY 1;
