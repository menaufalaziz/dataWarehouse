# Laporan Praktikum Modul 10 — Kualitas Data & Profiling

## Identitas

- Nama: Hasan Nur Ramadhan
- NIM: 124450013
- Kelas: Pergudangan Data
- Tanggal: 30 November 2026
- Batch yang diperiksa: `2026-01-15` (`batch_id = 3`)

## Tujuan

1. Memuat batch harian ke sumber tanpa mengubah data lama.
2. Menganalisis profil batch dan membandingkannya dengan batch sebelumnya untuk menemukan anomali.
3. Menyusun uji kualitas dbt, baik generic maupun singular, dengan severity yang sesuai.
4. Mengkarantina transaksi yang melanggar aturan bisnis tanpa membuang bukti.
5. Merekonsiliasi sumber dan gudang serta menjelaskan seluruh selisihnya.
6. Menyusun laporan dan scorecard kualitas.

## Lingkungan Praktikum

| Komponen | Keterangan |
|---|---|
| Terminal | `. '.\.workbench\shell\terminal.ps1'` |
| Sumber | `localhost:5433` / `nusamart_oltp` / `nusamart` |
| Gudang | `localhost:5434` / `nusamart_dw` |
| dbt | Core 1.11.15, postgres 1.11.0, target `dev` |
| Proyek dbt | `modul-08-dbt/`; salinan tanpa `target/`/`logs/` di `modul-10-kualitas/dbt/` |
| Profil dataset | `small` — angka laporan memakai hasil query lokal, bukan contoh naskah |

## Langkah dan Hasil

### 1. Pre-lab

Batch 4.050 baris per berkas dimuat dengan mekanisme loader Workbench (admin), karena peran `praktikum` hanya memiliki akses baca pada tabel sumber. Tidak ada `UPDATE`/`DELETE` pada baris lama. Sesudah muat, 3.950 transaksi bertanggal `2026-01-15` terverifikasi. Rincian ada di `pre-lab.md` dan `bukti-sumber-tidak-berubah.md`.

Pipeline `python modul-07-etl/pipeline.py --batch 2026-01-15` menghasilkan 3.950 baris staging dan 3.950 baris fakta untuk batch 3. Jumlah seluruh fakta menjadi 103.046 baris.

### 2. Profiling

`01-profiling.sql` dijalankan dan keluarannya disimpan di `profil-batch.txt`. Batch 3 menyimpang tajam: rata-rata harga `392.091,90` (2,44× batch 0), rata-rata kuantitas `1,000`, hanya 39 dari 240 toko yang mengirim, dan `96,797%` baris fakta memiliki `pelanggan_key = -1`.

Enam anomali ditemukan; tiga di antaranya saling lepas (tidak tumpang tindih) dan langsung berdampak pada angka:

| Anomali | Dimensi | Besaran |
|---|---|---:|
| Subtotal = 1,25 × hitungan | consistency | 39 baris, kelebihan `841.906,65` |
| Harga 1.000× (`86.349.410,00`) | accuracy | 14 baris, 78,01% nilai batch |
| Nomor struk ganda | uniqueness | 47 pasangan, nilai ganda `4.058.422,27` |
| 201 toko absen | completeness | 201 dari 240 toko |
| Keterlambatan | timeliness | 145 fakta + 101 transaksi belum ter-staging |
| Pelanggan unknown | completeness | 39,683% pada batch 3 |

Rincian dan bukti query ada di `temuan-anomali.md`.

### 3. Uji dbt

Proyek diperluas dari 7 model/8 uji menjadi 8 model/24 uji. Uji singular yang ditambahkan: `satu_versi_scd_aktif`, `subtotal_konsisten`, `keterlambatan_batch`, dan `total_penjualan_konsisten`. Model `agg_penjualan_bulanan` ditambahkan supaya uji konsistensi total memiliki lawan banding.

Sebelum tindakan perbaikan, `dbt test --store-failures` melaporkan 1 error (`subtotal_konsisten`) dan 1 warning (`keterlambatan_batch`, 145 baris). Perlu dicatat bahwa mart dbt saat itu belum dibangun ulang setelah batch 3, sehingga jumlah baris gagal yang dilaporkan (62) bukan merupakan hitungan akhir; hitungan otoritatif berasal dari profiling staging/fakta, yaitu 39 baris pada batch 3 dan 101 baris di seluruh batch.

### 4. Karantina

`ddl-karantina.sql` membuat `gudang.karantina_penjualan` dengan `baris_asli JSONB` dan indeks unik. `karantina-subtotal.sql` dijalankan tiga kali (uji idempotensi); setiap kali menghasilkan isi karantina dan fakta yang sama:

| Batch | Transaksi dikarantina | Baris struk tersimpan |
|---:|---:|---:|
| 0 | 61 | 291 |
| 1 | 1 | 5 |
| 3 | 39 | 39 |
| **Total** | **101** | **335** |

Sesudah karantina, `dbt build` ulang menghasilkan `fct_penjualan` 102.713 baris dan `agg_penjualan_bulanan` 27 baris. `dbt test --store-failures --no-partial-parse`: **23 PASS, 1 WARN, 0 ERROR**. Satu-satunya warning adalah keterlambatan, yang memang dirancang sebagai `warn`.

### 5. Rekonsiliasi

`02-reconciliation.sql` dijalankan dengan `-v tanggal_batch="'2026-01-15'" -v tanggal_key=20260115`. Hasil lengkap di `hasil-rekonsiliasi.txt`.

| Besaran | Sumber | Gudang | Selisih |
|---|---:|---:|---:|
| baris | 3.950 | 3.911 | 39 |
| transaksi unik | 3.950 | 3.911 | 39 |
| kuantitas | 3.950,00 | 3.911,00 | 39,00 |
| nilai | 1.549.604.924,41 | 1.545.395.390,77 | 4.209.533,64 |

Selisih tersebut dijelaskan **seluruhnya** oleh 39 transaksi yang dikarantina: 39 = 39 + 0 + 0 + 0, dan nilai `4.209.533,64` sama persis dengan nilai karantina batch 3. Tidak ada selisih yang belum terjelaskan.

Rekonsiliasi per toko menunjukkan 38 toko dengan selisih, masing-masing 1–2 baris; selisihnya mengikuti pola transaksi yang dikarantina, bukan kehilangan data per toko.

## Analisis

**Mengapa beberapa anomali tidak ditolak otomatis?** Karena severity mengikuti konsekuensi, bukan besaran. Subtotal salah mengubah angka sehingga `error`. Keterlambatan tidak mengubah kebenaran baris, hanya mengubah kapan angka stabil, sehingga `warn`. Pelanggan unknown juga tidak alasan untuk membuang transaksi; yang hilang adalah atribut, bukan transaksinya.

**Mengapa harga 1.000× lebih berbahaya daripada subtotal salah?** Subtotal salah hanya 39 baris dan nilainya `841.906,65`. Harga 1.000× hanya 14 baris tetapi menyumbang `1.208.891.740,00` atau 78,01% dari total batch. Keduanya lolos constraint karena nilai per kolom tetap positif; profiling antar-batch yang menemukannya.

**Mengapa 201 toko absen tidak terlihat oleh uji dbt?** Uji dbt memeriksa baris yang ada. Toko yang tidak mengirim tidak menghasilkan baris sama sekali, sehingga hanya perbandingan dengan `dim_toko` yang dapat melihatnya. Ini alasan rekonsiliasi tidak bisa digantikan oleh uji isi tabel.

**Mengapa karantina menyimpan `baris_asli`?** Karena transaksi yang ditolak tetap merupakan fakta yang pernah terjadi. Menyimpannya dalam `JSONB` memungkinkan audit, peninjauan ulang (`ditinjau`), dan pemuatan ulang bila keputusan berubah. Menghapusnya akan menghilangkan jejak sekaligus merusak rekonsiliasi.

**Apakah sumber berubah?** Tidak. Batch memang ditambahkan ke sumber sebagai bagian pre-lab, tetapi 34.986 baris `transaksi` dan 100.000 baris `transaksi_item` lama tetap utuh (hash tercatat). Seluruh tindakan kualitas dilakukan hanya di gudang.

## Kesimpulan

Batch `2026-01-15` tidak layak dipakai apa adanya. Profiling menemukan enam anomali; yang paling berdampak adalah harga 1.000× (78,01% nilai batch), subtotal 1,25× (39 baris), dan 47 struk ganda. Aturan `subtotal_konsisten` sudah diterapkan dan berhasil: 101 transaksi dikarantina, uji lulus tanpa error, dan seluruh selisih rekonsiliasi dapat dijelaskan sampai ke rupiah.

Tiga masalah masih terbuka dan memerlukan keputusan pemilik data: ambang harga wajar, penentuan salinan struk duplikat, dan SLA pengiriman 201 toko yang absen. Keterlambatan tetap dipantau sebagai peringatan, bukan kegagalan.

## Lampiran

| Berkas | Isi |
|---|---|
| `pre-lab.md` | Muat batch, verifikasi sumber, menjalankan pipeline |
| `profil-batch.txt` | Keluaran mentah `01-profiling.sql` |
| `temuan-anomali.md` | Enam anomali dengan query dan angka |
| `aturan-kualitas.md` | Daftar 24 uji dan kebijakan severity |
| `hasil-uji-sebelum-karantina.txt` | Log dbt test sebelum perbaikan |
| `ddl-karantina.sql`, `karantina-subtotal.sql` | Struktur dan penegakan karantina |
| `hasil-dbt-build-setelah-karantina.txt` | Log build akhir sesudah karantina |
| `hasil-uji-sesudah-karantina.txt` | Log test akhir dengan stored failures |
| `hasil-rekonsiliasi.txt` | Keluaran `02-reconciliation.sql` |
| `scorecard-kualitas.md` | Ringkasan status tiap dimensi |
| `jawaban-analisis.md` | Jawaban pertanyaan analisis |
| `latihan-10-1.md` | Latihan menakar ambang completeness |
| `latihan-10-2.md` | Latihan uji yang lolos padahal data salah |
| `bukti-sumber-tidak-berubah.md` | Hash dan hitungan sumber |
| `dbt/` | Salinan proyek dbt tanpa `target/` dan `logs/` |
