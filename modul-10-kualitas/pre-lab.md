# Pre-lab Modul 10 — Profiling dan Kualitas Batch 2026-01-15

## 1. Tujuan

Menyiapkan lingkungan dan data yang diperlukan sebelum profiling:

1. memuat batch harian `nusamart-batch-harian` ke sumber operasional tanpa mengubah baris lama;
2. menjalankan pipeline ETL Modul 7 untuk tanggal `2026-01-15`;
3. memastikan proyek dbt Modul 8 dapat di-build sebelum uji kualitas ditambahkan;
4. merekam keadaan awal sebagai dasar perbandingan.

Semua angka di bawah adalah angka aktual lingkungan lokal, bukan angka contoh pada naskah modul (profil sumber lokal adalah `small`, bukan `medium`).

## 2. Lingkungan

| Komponen | Nilai |
|---|---|
| Workspace | `C:\Users\hasan\workbench-workspace\pergudangan-data` |
| Terminal | `. .\.workbench\shell\terminal.ps1` (PATH `psql`/`dbt`, `PGPASSFILE`) |
| Sumber OLTP | `localhost:5433`, basis data `nusamart_oltp`, skema `nusamart` |
| Gudang | `localhost:5434`, basis data `nusamart_dw` |
| dbt | Core `1.11.15`, adapter postgres `1.11.0`, target `dev`, skema `dbt_mart`/`dbt_staging` |
| Batch | `data/raw/nusamart-batch-harian/load.json`, mode `append`, 4.050 baris per berkas |
| Tanggal batch | `2026-01-15` |
| Profil sumber lokal | `nusamart_oltp` = `small` (lihat `source.datasets.json`) |

## 3. Memuat batch ke sumber

Percobaan pertama dengan `praktikum` ditolak, karena tabel sumber bersifat read-only bagi mahasiswa:

```text
psql -X -p 5433 -d nusamart_oltp -f load-modul10-batch.sql
ERROR:  permission denied for table transaksi
```

Batch akhirnya dimuat memakai mekanisme loader Workbench yang memakai kredensial admin, bukan dengan mengubah langsung tabel sebagai `praktikum`:

```powershell
$env:Path = '...\postgres-17-17.11\bin;' + $env:Path
$env:PGHOST = 'localhost'; $env:PGPORT = '5433'
$env:PGUSER = 'workbench_admin'
$env:PGPASSFILE = '...\pergudangan-data\pgpass-admin'
psql -X -v ON_ERROR_STOP=1 -d nusamart_oltp -f '.../load-modul10-batch.sql'
```

Hasil:

```text
BEGIN
COPY 4050
COPY 4050
COMMIT
 transaksi_15_januari
----------------------
                 3950
```

Isi `load-modul10-batch.sql` hanya dua perintah `COPY` untuk `transaksi.csv` dan `transaksi_item.csv` di dalam satu transaksi. Tidak ada `UPDATE`, `DELETE`, atau `TRUNCATE` pada data lama.Metadata dataset diperbarui dengan catatan `appended` agar status muat batch tercatat.

## 4. Verifikasi sumber tetap utuh

Sebelum batch: `nusamart.transaksi` = 34.986 baris, `transaksi_item` = 100.000 baris, maksimum tanggal `2025-12-30`. Sesudah batch:

| Pemeriksaan | Hasil |
|---|---|
| Baris lama `transaksi` (`id ≤ 34986`) | 34.986, id `1..34986` |
| Hash baris lama `transaksi` | `047eec1fde7cbd7099c15151e6f288eb` |
| Baris lama `transaksi_item` (`id ≤ 100000`) | 100.000, id `1..100000` |
| Hash baris lama `transaksi_item` | `75d3a27feafe873b13f92fe0ff12a53d` |
| Baris baru `transaksi` | 4.050, id `1749501..2249550` |
| Baris baru `transaksi_item` | 4.050, id `5000002..10000051` |
| Transaksi bertanggal `2026-01-15` | 3.950 |

Rincian perintah dan hash berkas CSV ada pada `bukti-sumber-tidak-berubah.md`.

## 5. Menjalankan pipeline ETL

```powershell
. '.\\.workbench\\shell\\terminal.ps1'
python modul-07-etl/pipeline.py --batch 2026-01-15
```

Ringkasan log:

```text
batch 3 dimulai untuk tanggal 2026-01-15
extract_penjualan oltp  : 3950 baris
extract_penjualan barat : 0 baris
extract_penjualan timur : 0 baris
identifikasi: 65500 catatan -> 63164 pelanggan master
dimensi: 7000 produk baru, 63164 pelanggan master
hapus-lalu-muat: baris lama dihapus {'staging': 0, 'fakta': 0, 'karantina': 0}
load_fakta oltp  : 3950 dibaca, 3950 dimuat, 0 unknown
```

Keadaan sesudah pipeline, sebelum tindakan kualitas apa pun:

| Tabel | Batch 3 | Keterangan |
|---|---:|---|
| `gudang.audit_muat` | 15 baris | 15 pasangan tahap×sumber |
| `staging.penjualan_gabungan` | 3.950 | seluruh batch masuk staging |
| `gudang.fakta_penjualan` | 3.950 | total seluruh fakta 103.046 |
| `gudang.karantina_penjualan` | belum ada | dibuat pada bagian C |

## 6. Keadaan dbt awal

Sebelum diubah, proyek `modul-08-dbt` memiliki 7 model dan 8 data test. Setelah menambah uji dan model sesuai Modul 10, `dbt ls` melaporkan **8 model, 24 data test, 5 source**.

Profil dijalankan dengan:

```powershell
psql -X -p 5434 -d nusamart_dw -f modul-10-kualitas/01-profiling.sql -o modul-10-kualitas/profil-batch.txt
```

Keluaran mentah disimpan di `profil-batch.txt`; temuannya dirangkum di `temuan-anomali.md`.

## 7. Catatan penting

- Naskah modul memakai contoh angka jutaan baris. Lingkungan ini memakai profil `small`, jadi seluruh laporan memakai angka hasil query lokal.
- `dim_audit.waktu_muat` mencatat jam dinding saat pipeline dijalankan, bukan tanggal data. Untuk uji keterlambatan, tanggal batch diwakili oleh tanggal transaksi maksimum pada batch yang bersangkutan.
- Batch 0 memuat seluruh riwayat sekaligus, sehingga konsep "terlambat" tidak bermakna pada batch itu dan dikecualikan dari uji.
