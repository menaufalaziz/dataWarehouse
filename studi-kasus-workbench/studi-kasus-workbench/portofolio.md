# Portofolio Studi Kasus — Gudang Data untuk Workbench

## Identitas Kelompok

- Kode kelompok: K5
- Proses bisnis: Pemeriksaan checkpoint
- Anggota 1 (nama, NIM): Nayla Salsabila Fathianisa
- Anggota 2 (nama, NIM): Raihan Azwar Faqih Wijaya, 124450032
- Anggota 3 (nama, NIM): Naufal Aziz Ferdian
- Versi data kasus (lihat tab Studi Kasus): **2026-10-08.2**

## 1. Sumber dan Kebutuhan

Empat angka awal (orang, kelas, tugas, percobaan kiriman):

| orang | kelas | tugas | percobaan_kiriman |
|:---|:---|:---|:---|
| 270 | 5 | 58 | 1457 |

Tabel sumber utama proses kami dan jumlah barisnya:
Kode kelompok kami adalah `K5`, maka tabel sumber utama kami adalah `sumber.checkpoint_runs` dengan **0 baris**.

```sql
SELECT COUNT(*) AS jumlah_baris FROM sumber.checkpoint_runs;
```

Bukti:

| jumlah_baris |
|:---|
| 0 |

Tiga temuan profiling:

1. Tabel sumber `sumber.checkpoint_runs` saat ini kosong (0 baris), menandakan riwayat eksekusi checkpoint belum terekam pada dataset kelas ini.
2. Kolom waktu `created_at` bertipe `TEXT`, bukan tipe `TIMESTAMP` / `TIMESTAMPTZ`, sehingga perlu dirapikan dan dikonversi ke waktu lokal WIB untuk dihubungkan ke `dim_tanggal`.
3. Kolom `duration_ms` disimpan dalam milidetik mentah (perlu dirapikan ke satuan detik agar lebih mudah dipahami pengguna),

| Siapa | Ingin tahu | Untuk memutuskan |
|:---|:---|:---|
| Dosen Pengampu | Jumlah eksekusi checkpoint yang **gagal pengujian** per modul per minggu kuliah | Modul praktikum mana yang paling banyak membuat mahasiswa gagal tes otomatis (checkpoint) sehingga perlu pembahasan khusus di kelas |
| Asisten Praktikum | Jumlah eksekusi checkpoint yang **lulus pengujian** serta rata-rata durasi eksekusinya per kelas per mahasiswa | Mahasiswa mana yang masih kesulitan meloloskan checkpoint dan butuh didampingi saat sesi praktikum di lab |
| Dosen PJ Praktikum | Rata-rata berapa kali mahasiswa mengulang percobaan sebelum akhirnya berhasil **lulus checkpoint** per moudl | Apakah pengujian otomatis (checkpoint) modul tersebut terlalu rumit atau petunjuknya yang kurang jelas |

## 2. Skema Bintang

| Langkah | Jawaban kelompok |
|:---|:---|
| 1. Proses | Mahasiswa menjalankan pemeriksaan otomatis (checkpoint) kode praktikum di Workbench |
| 2. Grain | Satu kali eksekusi pemeriksaan checkpoint oleh satu mahasiswa untuk satu modul praktikum pada waktu tertentu |
| 3. Dimensi | Tanggal eksekusi (`dim_tanggal`), Mahasiswa (`dim_mahasiswa`), Modul praktikum (`dim_modul`) |
| 4. Measure | Jumlah eksekusi, eksekusi lulus (passed), eksekusi gagal (failed), dan durasi eksekusi (detik) |

Kalimat grain: Satu baris mewakili satu kali eksekusi pemeriksaan checkpoint oleh satu mahasiswa untuk satu modul praktikum pada waktu tertentu.

Gambar skema bintang (nama berkas gambar): "skema-bintang.png"

Uji grain (baris fakta, kejadian sumber, selisih):

| baris_fakta | kejadian_sumber | selisih |
|:---|:---|:---|
| 0 | 0 | 0 |

## 3. Histori dan Penanda

| Dimensi | Atribut yang bisa berubah | Bila berubah | Alasan |
|:---|:---|:---|:---|
| `dim_keanggotaan` | `grup` | Dibuat versi baru (SCD Type 2) | Riwayat eksekusi checkpoint saat mahasiswa berada di grup lama harus tetap tercatat pada grup lamanya dan tidak ikut berpindah ke grup baru. |
| `dim_keanggotaan` | `status_anggota` | Dibuat versi baru (SCD Type 2) | Perubahan status (misal aktif menjadi tidak aktif/cuti) memiliki implikasi penilaian pada rentang waktu berlakunya. |
| `dim_mahasiswa` | `status_akun` | Ditimpa (SCD Type 1) | Hanya perlu mengetahui status akun mahasiswa saat ini (aktif/nonaktif) untuk keperluan profil umum tanpa melacak riwayat waktu. |
| `dim_modul` | `judul_modul` | Ditimpa (SCD Type 1) | Perubahan nama modul biasanya berupa perbaikan redaksi atau koreksi nama yang berlaku surut. |

Hasil empat diagnostik versi (kini ganda, tanpa baris kini, celah, irisan):

| kini_ganda | tanpa_baris_kini | celah | irisan |
|:---|:---|:---|:---|
| 0 | 0 | 0 | 0 |

Catatan: perpindahan grup pada data ini adalah simulasi.

## 4. Jenis Fakta dan Sifat Measure

- **Jenis fakta:** Transaction fact table
- **Kapan sebuah baris lahir:** Satu baris lahir seketika saat mahasiswa menjalankan (menekan tombol uji) pemeriksaan checkpoint di Workbench.
- **Apakah baris pernah diubah:** Tidak pernah (write-once / append-only). Sekali eksekusi selesai tercatat, hasil dan durasi pengujian menjadi fakta historis yang permanen.

| Measure | Sifat | Alasan |
|:---|:---|:---|
| jumlah_eksekusi | Additive | Dapat dijumlahkan secara bermakna melalui semua dimensi (per tanggal, per mahasiswa, per modul, dan per kelas). |
| lulus | Additive | Dapat dijumlahkan melalui semua dimensi untuk menghitung total kejadian checkpoint yang berhasil lolos pengujian. |
| gagal | Additive | Dapat dijumlahkan melalui semua dimensi untuk menghitung total kejadian checkpoint yang tidak lolos pengujian. |
| durasi_detik | Additive | Dapat dijumlahkan untuk mengukur total konsumsi waktu eksekusi pengujian, atau dihitung nilai rata-ratanya (AVG) untuk melihat performa kecepatan uji. |

Baris bus matrix proses kami:
Di arsitektur gudang data Workbench, proses bisnis kita berbagi dimensi bersama (conformed dimensions):

| Proses Bisnis | Dimensi Tanggal | Dimensi Mahasiswa | Dimensi Keanggotaan | Dimensi Modul | Dimensi Tugas |
|:---|:---|:---|:---|:---|:---|
| Pemeriksaan Checkpoint (K5) | X | X | X | X | - |
| *(Tanda X menandakan dimensi yang terhubung langsung dengan fakta kelompok K5).* | | | | | |

Pertanyaan drill-across dan query-nya (lihat `bukti.sql`):
Aturan penting Kimball: Dua tabel fakta dari proses berbeda (fakta_checkpoint dan fakta_pengumpulan) tidak boleh di-JOIN langsung. Keduanya harus diringkas (aggregate) terlebih dahulu pada dimensi yang sama, lalu hasilnya disandingkan.

- Pertanyaan Drill-Across: *"Bagaimana perbandingan antara keaktifan mahasiswa melakukan uji coba checkpoint dengan hasil pengumpulan tugas akhir mereka pada setiap modul praktikum?"*

- Query Drill-Across:

```sql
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
```

## 5. Desain Fisikal

| Kolom | Tipe sebelum | Tipe sesudah | Query bukti |
|:---|:---|:---|:---|
| `attempt_id` | `TEXT` (37 byte) | `UUID` (16 byte) | `SELECT COUNT(*) AS baris, COUNT(*) FILTER (WHERE id~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') AS berbentuk_uuid FROM sumber. submission_attempts;` (1457 dari 1457 baris berbentuk UUID) |
| `lulus`, `gagal` | `INTEGER` (4 byte) | `SMALLINT` (2 byte) | Nilai penanda hanya bernilai 0 atau 1, cukup ditampung `SMALLINT` sehingga menghemat 2 byte per kolom |
| `urutan kolom` | acak | 8, 4, 2 byte | Kolom diurutkan dari 8 byte (`TIMESTAMPTZ`), 4 byte (`INTEGER`), lalu 2 byte (`SMALLINT`) untuk menghilangkan *alignment padding* di memori dan disk |

Lebar baris sebelum dan sesudah (byte):
149 byte (sebelum perbaikan) menjadi 118 byte (sesudah perbaikan tipe & urutan kolom, menghemat 31 byte per baris atau \~21%).

| Constraint | Pelanggaran sebelum dipasang | Perintah yang ditolak | Pesan galat |
|:---|:---:|:---|:---|
| `ck_checkpoint_penanda` | 0 | `INSERT INTO gudang.fakta_checkpoint (tanggal_key, mahasiswa_key, modul_key,keanggotaan_key, run_id, status, waktu_eksekusi, jumlah_eksekusi, lulus, gagal, durasi_detik) VALUES (20261008, 1, 1, 1, 'uji-gagal', 'passed', NOW(), 1, 99, 0, 10.0);` | `ERROR: new row for relation "fakta_checkpoint" violates check constraint "ck_checkpoint_penanda"` |
| `ck_checkpoint_durasi` | 0 | `INSERT INTO gudang.fakta_checkpoint (tanggal_key, mahasiswa_key, modul_key,keanggotaan_key, run_id, status, waktu_eksekusi, jumlah_eksekusi, lulus, gagal, durasi_detik) VALUES (20261008, 1, 1, 1, 'uji-durasi-negatif', 'passed', NOW(), 1, 1, 0, -5.5);` | `ERROR: new row for relation "fakta_checkpoint" violates check constraint "ck_checkpoint_durasi"` |
| `ck_checkpoint_jumlah` | 0 | `INSERT INTO gudang.fakta_checkpoint (tanggal_key, mahasiswa_key, modul_key,keanggotaan_key, run_id, status, waktu_eksekusi, jumlah_eksekusi, lulus, gagal, durasi_detik) VALUES (20261008, 1, 1, 1, 'uji-jumlah-nol', 'passed', NOW(), 0, 1, 0, 10.0);` | `ERROR: new row for relation "fakta_checkpoint" violates check constraint "ck_checkpoint_jumlah"` |

Baris bawaan (kunci 0) yang dipakai dan artinya:

1. `keanggotaan_key = 0`: Mewakili kondisi ketika mahasiswa menjalankan uji checkpoint tetapi belum atau tidak terdaftar secara resmi di kelas mana pun (`(tidak terdaftar)`). Ini mencegah adanya foreign key bernilai NULL.
2. `tanggal_key = 0`: Mewakili kondisi tanggal kejadian yang belum terjadi atau tidak diketahui (`(belum terjadi)`), mengarah ke tanggal default '9999-12-31'.

## 6. Optimisasi

| Kode | Pengguna | Query | Perkiraan per hari |
|:---|:---|:---|:---|
| Q1 | Dosen / Koordinator | Agregasi mingguan aktivitas checkpoint per modul (`fakta_checkpoint` JOIN `dim_tanggal`, `dim_modul`, GROUP BY `minggu_kuliah`, `judul_modul`) | 50 |
| Q2 | Mahasiswa | Riwayat eksekusi checkpoint individu (`fakta_checkpoint` JOIN `dim_mahasiswa`, `dim_modul` WHERE `user_id = 'MHS-001'` ORDER BY `waktu_eksekusi DESC`) | 1.000 |
| Q3 | Asisten / Auditor | Pencarian rincian run tunggal (`fakta_checkpoint` JOIN `dim_mahasiswa`, `dim_modul` WHERE `run_id = '0006ac77-690d-42f7-8133-fd49b75c52a9'`) | 100 |

| Tindakan | Halaman Q1 | Halaman Q2 | Halaman Q3 | Yang dibeli | Yang dibayar |
|:---|---:|---:|---:|:---|:---|
| Keadaan awal | 6 | 3 | 1 | Baseline sebelum optimisasi tabel | - |
| Tabel Agregat (`mart.agg_checkpoint_mingguan`) | 0 | 3 | 1 | Mengeliminasi beban 3-way table JOIN dan komputasi agregasi berat pada dashboard mingguan dosen (Q1) | Ruang disk tambahan untuk tabel agregat dan overhead proses refresh saat ETL dijalankan |

Tindakan yang kami putuskan tidak dilakukan, dan alasannya:

1. **Partisi Tabel (*Range Partitioning* per Bulan/Semester)**: Volume data transaksi checkpoint pada skala operasional semesteran masih di bawah puluhan ribu baris (jauh di bawah batas jutaan baris di mana partisi memberikan keuntungan efisiensi I/O). Menerapkan partisi justru menambah beban katalog bagi *query planner*,mempersulit penerapan constraint unik (`run_id` dan *composite grain primary key*), serta berpotensi memperlambat Q2 dan Q3 karena harus memindai seluruh partisi (*all-partition scan*) jika filter waktu tidak disertakan oleh aplikasi.
2. **Indeks Sekunder Tambahan pada `mahasiswa_key`**: Kolom `mahasiswa_key` sudah berada pada posisi pertama di *composite primary key* `pk_fakta_checkpoint (mahasiswa_key, modul_key, run_id)`, sehingga PostgreSQL secara otomatis memanfaatkan indeks tersebut untuk Q2 tanpa perlu membuat indeks terpisah yang akan memperlambat operasi penulisan (*insert overhead*) pada proses ETL.

## 7. Temuan dan Keterbatasan

**Satu temuan dari data:** Dari profiling data sumber, tabel `sumber.checkpoint_runs` memiliki 0 baris pada dataset awal (*seed-0*),berbanding terbalik dengan tabel `sumber.submission_attempts` yang memiliki 1.457 baris kiriman dari 270 mahasiswa pada 58 tugas. Hal ini mengindikasikan bahwa mahasiswa dapat langsung mengumpulkan tugas akhir tanpa kewajiban menjalankan pengujian otomatis checkpoint lokal terlebih dahulu. Oleh karena itu, skema gudang data dirancang fleksibel dengan *conformed dimensions* dan baris bawaan (*zero-key*) agar kueri analitik lintas proses (*drill-across*) tetap dapat menyandingkan progres pengujian dan nilai akhir tanpa kehilangan baris data.

Keterbatasan data dan rancangan kami:

1. Nilai sudah ditukar antar-mahasiswa di dalam tugas yang sama.
2. Perpindahan grup adalah simulasi.
3. Tabel sumber `checkpoint_runs` pada data awal belum memiliki riwayat eksekusi aktual (0 baris), sehingga pengujian beban dan verifikasi *query throughput* analitik dilakukan pada struktur skema dan indeks(*structural/edge-case benchmark*), belum mencerminkan pola *peak concurrency* saat ratusan mahasiswa menguji kode secara serentak mendekati tenggat praktikum.
