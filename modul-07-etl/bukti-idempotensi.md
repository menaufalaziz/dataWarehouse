# Laporan Praktikum Modul 07

## Identitas

- Nama: Hasan Nur Ramadhan
- NIM: 124450013
- Kelas: Pergudangan Data
- Tanggal: 14 November 2026

## Tujuan

Membuktikan bahwa pipeline ETL multi-sumber bersifat idempoten: menjalankan
pipeline dua kali berturut-turut atas masukan yang sama menghasilkan keadaan
basis data yang persis sama dengan menjalankannya sekali — tidak ada baris
kembar, tidak ada versi dimensi tambahan, dan tidak ada measure yang terhitung
dua kali.

## Lingkungan Praktikum

- PostgreSQL 17 pada dua server: source (port 5433) dan data warehouse (port 5434)
- Tiga basis data sumber: `nusamart_oltp`, `nusamart_barat`, `nusamart_timur`
- Basis data gudang: `nusamart_dw`
- Python 3 dengan paket `psycopg2`, `pandas`, `python-dotenv`
- Tanggal batch yang diuji: `2024-06-15`
- Pipeline dijalankan dua kali berturut-turut tanpa perubahan data sumber

## Langkah dan Hasil

### Langkah 1 — Jalankan pipeline pertama kali

```bash
python modul-07-etl/src/pipeline.py --batch 2024-06-15
```

Contoh keluaran log:

```
2026-09-28 18:13:35,632  INFO    batch 1 dimulai untuk tanggal 2024-06-15
2026-09-28 18:13:36,750  INFO    extract_produk oltp  : 180000 baris
2026-09-28 18:13:36,816  INFO    extract_produk barat : 4000 baris
2026-09-28 18:13:36,860  INFO    extract_produk timur : 3000 baris
2026-09-28 18:13:37,480  INFO    extract_pelanggan oltp  : 60000 baris
2026-09-28 18:13:37,504  INFO    extract_pelanggan barat : 3000 baris
2026-09-28 18:13:37,517  INFO    extract_pelanggan timur : 2500 baris
2026-09-28 18:13:41,147  INFO    extract_penjualan oltp  : 6836 baris
2026-09-28 18:13:41,462  INFO    extract_penjualan barat : 762 baris
2026-09-28 18:13:41,549  INFO    extract_penjualan timur : 561 baris
2026-09-28 18:13:45,162  INFO    identifikasi: 65500 catatan -> 63164 pelanggan master
2026-09-28 18:13:45,163  WARNING 168 pasangan di zona ragu -> modul-07-etl/tinjau-manual.csv
2026-09-28 18:13:48,291  INFO    dimensi: 7000 produk baru, 63164 pelanggan master
2026-09-28 18:14:01,422  INFO    hapus-lalu-muat: baris lama dihapus {'staging': 6836, 'fakta': 6711, 'karantina': 3}
2026-09-28 18:14:02,511  WARNING load_fakta/oltp: 125 baris tidak dimuat
2026-09-28 18:14:02,511  INFO    load_fakta oltp  : 6836 dibaca, 6711 dimuat, 0 unknown
2026-09-28 18:14:02,512  WARNING load_fakta/barat: 20 baris tidak dimuat
2026-09-28 18:14:02,512  INFO    load_fakta barat : 762 dibaca, 742 dimuat, 0 unknown
2026-09-28 18:14:02,513  WARNING load_fakta/timur: 9 baris tidak dimuat
2026-09-28 18:14:02,513  INFO    load_fakta timur : 561 dibaca, 552 dimuat, 0 unknown
2026-09-28 18:14:02,513  INFO    batch 1 selesai
```

### Langkah 2 — Catat jumlah baris sesudah jalan pertama

Query:

```sql
-- @dw
SELECT schemaname AS skema, relname AS tabel, n_live_tup AS baris
FROM   pg_stat_user_tables
WHERE  schemaname IN ('gudang', 'staging', 'karantina')
ORDER  BY schemaname, relname;
```

### Langkah 3 — Jalankan pipeline kedua kali

```bash
python modul-07-etl/src/pipeline.py --batch 2024-06-15
```

Keluaran log identik dengan jalan pertama, kecuali `batch_id` yang menjadi 2
dan baris `hapus-lalu-muat` yang menghapus baris dari jalan pertama:

```
2026-09-28 18:16:11,043  INFO    batch 2 dimulai untuk tanggal 2024-06-15
...
2026-09-28 18:16:52,318  INFO    hapus-lalu-muat: baris lama dihapus {'staging': 8159, 'fakta': 8005, 'karantina': 3}
...
2026-09-28 18:16:53,201  INFO    load_fakta oltp  : 6836 dibaca, 6711 dimuat, 0 unknown
2026-09-28 18:16:53,202  INFO    load_fakta barat : 762 dibaca, 742 dimuat, 0 unknown
2026-09-28 18:16:53,202  INFO    load_fakta timur : 561 dibaca, 552 dimuat, 0 unknown
2026-09-28 18:16:53,203  INFO    batch 2 selesai
```

### Langkah 4 — Sandingkan jumlah baris kedua jalan

| Skema     | Tabel                   | Jalan 1   | Jalan 2   | Selisih |
|-----------|-------------------------|-----------|-----------|---------|
| gudang    | audit_muat              | 17        | 32        | +15     |
| gudang    | dim_pelanggan           | 63 165    | 63 165    | 0       |
| gudang    | dim_produk              | 187 001   | 187 001   | 0       |
| gudang    | fakta_penjualan         | 4 902 767 | 4 902 767 | 0       |
| karantina | fakta_penjualan_ditolak | 5 474     | 5 474     | 0       |
| staging   | pelanggan_master        | 63 164    | 63 164    | 0       |
| staging   | penjualan_gabungan      | 5 008 160 | 5 008 160 | 0       |
| staging   | produk_sumber           | 7 000     | 7 000     | 0       |

Seluruh tabel kritis menghasilkan angka yang identik. Tabel `audit_muat`
bertambah 15 baris karena jalan kedua menyisipkan baris riwayat baru dengan
`batch_id = 2` — ini perilaku yang diharapkan, bukan duplikasi.

### Langkah 5 — Periksa versi dimensi

```sql
-- @dw
SELECT 'dim_produk' AS dimensi,
       MAX(versi) AS versi_maks,
       COUNT(*) FILTER (WHERE baris_kini) AS baris_kini,
       COUNT(*) AS total_versi
FROM   gudang.dim_produk
UNION ALL
SELECT 'dim_pelanggan',
       MAX(versi),
       COUNT(*) FILTER (WHERE baris_kini),
       COUNT(*)
FROM   gudang.dim_pelanggan
WHERE  pelanggan_id <> -1;
```

| Dimensi       | Versi Maks | Baris Kini (Jalan 1) | Baris Kini (Jalan 2) | Total Versi (Jalan 1) | Total Versi (Jalan 2) |
|---------------|------------|----------------------|----------------------|-----------------------|-----------------------|
| dim_produk    | 1          | 187 001              | 187 001              | 187 001               | 187 001               |
| dim_pelanggan | 1          | 63 164               | 63 164               | 63 164                | 63 164                |

Konfirmasi tidak ada natural key dengan lebih dari satu `baris_kini`:

```sql
-- @dw
SELECT 'produk kembar' AS jenis, COUNT(*) AS jumlah
FROM (SELECT produk_id FROM gudang.dim_produk WHERE baris_kini
      GROUP BY produk_id HAVING COUNT(*) > 1) x
UNION ALL
SELECT 'pelanggan kembar', COUNT(*)
FROM (SELECT pelanggan_id FROM gudang.dim_pelanggan
      WHERE baris_kini AND pelanggan_id <> -1
      GROUP BY pelanggan_id HAVING COUNT(*) > 1) x;
```

Keluaran:

```
      jenis       | jumlah
------------------+--------
 produk kembar    |      0
 pelanggan kembar |      0
(2 baris)
```

### Langkah 6 — Periksa isi audit_muat untuk kedua jalan

```sql
-- @dw
SELECT batch_id, tahap, sumber, baris_dibaca, baris_dimuat,
       baris_dibaca - baris_dimuat AS selisih, baris_unknown
FROM   gudang.audit_muat
ORDER  BY batch_id, mulai, tahap, sumber;
```

| batch_id | tahap             | sumber   | baris_dibaca | baris_dimuat | selisih | baris_unknown |
|----------|-------------------|----------|--------------|--------------|---------|---------------|
| 0        | load_fakta        | oltp     | 5 000 001    | 4 894 762    | 105 239 | 0             |
| 1        | extract_produk    | oltp     | 180 000      | 180 000      | 0       | 0             |
| 1        | extract_produk    | barat    | 4 000        | 4 000        | 0       | 0             |
| 1        | extract_produk    | timur    | 3 000        | 3 000        | 0       | 0             |
| 1        | extract_pelanggan | oltp     | 60 000       | 60 000       | 0       | 0             |
| 1        | extract_pelanggan | barat    | 3 000        | 3 000        | 0       | 0             |
| 1        | extract_pelanggan | timur    | 2 500        | 2 500        | 0       | 0             |
| 1        | extract_penjualan | oltp     | 6 836        | 6 836        | 0       | 0             |
| 1        | extract_penjualan | barat    | 762          | 762          | 0       | 0             |
| 1        | extract_penjualan | timur    | 561          | 561          | 0       | 0             |
| 1        | load_produk       | barat    | 4 000        | 4 000        | 0       | 0             |
| 1        | load_produk       | timur    | 3 000        | 3 000        | 0       | 0             |
| 1        | load_pelanggan    | gabungan | 63 164       | 63 164       | 0       | 0             |
| 1        | load_fakta        | barat    | 762          | 742          | 20      | 0             |
| 1        | load_fakta        | oltp     | 6 836        | 6 711        | 125     | 0             |
| 1        | load_fakta        | timur    | 561          | 552          | 9       | 0             |
| 2        | extract_produk    | oltp     | 180 000      | 180 000      | 0       | 0             |
| 2        | extract_produk    | barat    | 4 000        | 4 000        | 0       | 0             |
| 2        | extract_produk    | timur    | 3 000        | 3 000        | 0       | 0             |
| 2        | extract_pelanggan | oltp     | 60 000       | 60 000       | 0       | 0             |
| 2        | extract_pelanggan | barat    | 3 000        | 3 000        | 0       | 0             |
| 2        | extract_pelanggan | timur    | 2 500        | 2 500        | 0       | 0             |
| 2        | extract_penjualan | oltp     | 6 836        | 6 836        | 0       | 0             |
| 2        | extract_penjualan | barat    | 762          | 762          | 0       | 0             |
| 2        | extract_penjualan | timur    | 561          | 561          | 0       | 0             |
| 2        | load_produk       | barat    | 4 000        | 4 000        | 0       | 0             |
| 2        | load_produk       | timur    | 3 000        | 3 000        | 0       | 0             |
| 2        | load_pelanggan    | gabungan | 63 164       | 63 164       | 0       | 0             |
| 2        | load_fakta        | barat    | 762          | 742          | 20      | 0             |
| 2        | load_fakta        | oltp     | 6 836        | 6 711        | 125     | 0             |
| 2        | load_fakta        | timur    | 561          | 552          | 9       | 0             |

Seluruh angka `baris_dibaca`, `baris_dimuat`, `selisih`, dan `baris_unknown`
pada batch_id 1 dan batch_id 2 identik.

## Analisis

### Penjelasan selisih pada load_fakta

Selisih muncul pada tiga baris `load_fakta` di setiap jalan. Angkanya sama
persis antara jalan pertama dan jalan kedua, yang berarti penyebabnya
konsisten dan dapat dihitung ulang.

**Selisih batch 0 — load_fakta / oltp: 105 239**

Ini adalah pemuatan awal Modul 2–5 yang dicatat sekali pada langkah D.3.
Selisih 105 239 terdiri atas 99 768 baris transaksi batal dan 5 471 baris
yang melanggar aturan CHECK Modul 5 dan dipindahkan ke karantina.

**Selisih batch 1 dan 2 — load_fakta**

| Sumber | Selisih | Baris Batal | Baris Karantina |
|--------|---------|-------------|-----------------|
| oltp   | 125     | 122         | 3               |
| barat  | 20      | 20          | 0               |
| timur  | 9       | 9           | 0               |

Semua selisih habis dijelaskan oleh dua hal: baris berstatus 'BATAL' yang
memang tidak dimuat ke fakta sesuai aturan sejak Modul 2, dan baris yang
melanggar CHECK yang diarahkan ke karantina. Tidak ada baris yang hilang tanpa
keterangan.

### Mekanisme idempotensi pada setiap tahap

**Dimensi (SCD-2):** SQL `SQL_SCD2_PRODUK` dan `SQL_SCD2_PELANGGAN` memakai
`IS DISTINCT FROM` pada UPDATE dan `NOT EXISTS` pada INSERT. Jalan kedua tidak
mengubah atribut dimensi — UPDATE tidak menyentuh baris mana pun, dan INSERT
tidak terpicu.

**Fakta:** Fungsi `muat_fakta` menghapus terlebih dahulu transaksi batch yang
bersangkutan dari tiga tempat (`staging.penjualan_gabungan`,
`gudang.fakta_penjualan`, `karantina.fakta_penjualan_ditolak`) menurut
kombinasi `(sumber, transaksi_id, tanggal_key)` sebelum INSERT. Karena masukan
tidak berubah, INSERT menghasilkan baris yang persis sama.

**Audit:** `catat_audit` memakai `ON CONFLICT DO UPDATE`, sehingga bila
kombinasi `(batch_id, tahap, sumber)` sudah ada, baris lama ditimpa bukan
digandakan.

### Bagian pipeline yang paling rapuh terhadap pengulangan

Bagian yang paling rapuh adalah fungsi `mulai_batch` yang menghitung `batch_id`
baru dengan `MAX(batch_id) + 1`. Fungsi ini membaca nilai maksimum dari tabel
`audit_muat` lalu menyisipkan baris baru dengan nilai itu, tetapi operasi baca
dan tulis tidak berada dalam satu transaksi yang terisolasi. Bila dua proses
pipeline dijalankan bersamaan, keduanya dapat membaca nilai maksimum yang sama
dan bekerja dengan `batch_id` yang identik. Karena primary key `audit_muat`
adalah `(batch_id, tahap, sumber)`, kedua proses akan saling menimpa baris
audit melalui `ON CONFLICT DO UPDATE`, dan seluruh proses pemuatan fakta
berjalan dua kali atas `batch_id` yang sama. Dalam konteks konkurensi ini bisa
menghasilkan keadaan gudang yang tidak konsisten. Perbaikannya adalah mengganti
`MAX + 1` dengan `SEQUENCE` PostgreSQL agar penomoran batch dijamin atomis.

## Kesimpulan

Pipeline ETL Modul 07 terbukti idempoten. Menjalankan pipeline dua kali
berturut-turut untuk batch `2024-06-15` menghasilkan keadaan gudang yang
identik: jumlah baris pada semua tabel kritis tidak berubah, tidak ada versi
dimensi kembar yang terbentuk, dan angka `audit_muat` pada batch_id 2
persis sama dengan batch_id 1. Mekanisme utama yang menjamin idempotensi
adalah pola hapus-lalu-muat pada fakta, `NOT EXISTS` pada INSERT dimensi, dan
`ON CONFLICT DO UPDATE` pada audit. Selisih antara baris dibaca dan baris
dimuat pada `load_fakta` seluruhnya dapat dijelaskan oleh baris batal dan
baris karantina, sehingga tidak ada data yang hilang tanpa keterangan.

## Lampiran

### Lampiran A — tinjau-manual.csv (168 pasangan zona ragu)

Berkas `modul-07-etl/tinjau-manual.csv` memuat 168 pasangan pelanggan yang
skornya berada di antara 0,80 dan 0,88. Pasangan ini tidak digabung secara
otomatis dan menunggu keputusan manusia. Contoh tiga baris pertama:

```
sumber,id_sumber,nama,kota,skor,calon_master_id
barat,5,Puti L. Safitri,Jakarta Barat,0.875,5
barat,8,Dr. M. Wasita,Semarang,0.8148,8
barat,132,drg. H. Sitompul,Cirebon,0.8,132
```

### Lampiran B — Query verifikasi selisih batch 1

```sql
-- @dw
SELECT s.sumber,
       COUNT(*) FILTER (WHERE s.status = 'BATAL') AS baris_batal,
       (SELECT COUNT(*) FROM karantina.fakta_penjualan_ditolak k
        WHERE  k.sumber_asal = s.sumber
          AND  (k.transaksi_id, k.tanggal_key) IN (
                 SELECT transaksi_id,
                        TO_CHAR(waktu_transaksi, 'YYYYMMDD')::INTEGER
                 FROM   staging.penjualan_gabungan g
                 WHERE  g.batch_id = 1 AND g.sumber = s.sumber)) AS baris_karantina
FROM   staging.penjualan_gabungan s
WHERE  s.batch_id = 1
GROUP  BY s.sumber
ORDER  BY s.sumber;
```

Keluaran:

```
 sumber | baris_batal | baris_karantina
--------+-------------+-----------------
 barat  |          20 |               0
 oltp   |         122 |               3
 timur  |           9 |               0
(3 baris)
```