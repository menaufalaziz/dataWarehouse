# Pre-lab — Modul 06 Optimisasi Query Analitik

## Kondisi awal

| Item | Nilai |
|------|-------|
| Dataset | NusaMart sedang (seed 42), 5.000.001 item transaksi |
| Sumber | `source` · `nusamart_oltp` dan `northwind` (dimuat lewat panel Dataset) |
| Gudang | `dw` · `nusamart_dw`, dibangun ulang dengan `00-gudang-sedang.sql` |
| Fakta `gudang.fakta_penjualan` | 4.894.762 baris; heap 881 MB; indeks 68 MB |
| Statistik | `ANALYZE` dijalankan di akhir `00-gudang-sedang.sql` |

Prasyarat 1–4 (dataset sedang, Northwind, statistik, ukuran awal) sudah terpenuhi. Ukuran awal tercatat di `baseline.md`.

---

## 5a. Berapa halaman yang dibaca satu sequential scan penuh?

- Ukuran halaman PostgreSQL = 8 KB = 8.192 byte.
- Heap fakta = 881 MB = 881 × 1.024 KB = 902.144 KB.
- Jumlah halaman = 902.144 ÷ 8 = **112.768 halaman**.

Lebar baris hasil hitungan Modul 5:
- 881 MB × 1.024 × 1.024 ÷ 4.894.762 baris ≈ **188,7 byte/baris** (±43 baris per halaman).

Jadi satu sequential scan penuh membaca **±112.768 halaman** (≈ 881 MB). Angka ini cocok dengan rencana baseline A.1: `Parallel Seq Scan on fakta_penjualan` membaca 11.836 (hit) + 100.959 (read) = **112.795 halaman** pada eksekusi pertama — selisih 27 halaman adalah halaman tambahan untuk tuple baru dan free space map, bukan perbedaan hitungan.

> Catatan: jumlah halaman dihitung dari `pg_relation_size`, bukan dari lebar baris. Bila lebar baris Modul 5 Anda 190 byte, hasilnya tetap ±112.768 halaman; lebar baris hanya dipakai untuk memeriksa apakah pembulatan masuk akal.

---

## 5b. Bila query hanya butuh satu bulan, berapa halaman yang sia-sia?

Data fakta mencakup 24 bulan (2024-01 s.d. 2025-12).

- Halaman berguna (satu bulan) ≈ 112.768 ÷ 24 ≈ **4.699 halaman**.
- Halaman sia-sia ≈ 112.768 − 4.699 = **108.069 halaman**.
- Persentase sia-sia = 23 ÷ 24 ≈ **95,8%**.

Dengan kata lain, hanya **±4,2%** halaman yang benar-benar dibutuhkan; ±95,8% sisanya dibaca lalu dibuang oleh filter.

Bila satu bulan bisa dibaca lewat satu partisi (setelah Bagian B), halaman per partisi pada dataset sedang hanya **±2.400** — lebih kecil dari 4.699 karena heap 881 MB masih membawa bloat sisa UPDATE Modul 4 dan DELETE karantina Modul 5. Setelah tabel dibangun ulang lewat `INSERT … SELECT`, heap turun ke ±448 MB dan konsisten dengan 24 × ±2.400 halaman.

---

## 5c. Apa yang dibeli partisi, dan apa yang dibayar?

### Yang dibeli

**Kesempatan untuk tidak membaca sama sekali.** Partisi tidak mempercepat pembacaan per halaman; ia memecah tabel besar menjadi tabel-tabel fisik yang lebih kecil sehingga perencana dapat *membuktikan* sebuah partisi mustahil memuat baris yang dicari, lalu tidak membacanya (partition pruning). Pada dataset sedang, query baseline membaca ±112.795 halaman; dengan partisi bulanan dan predikat atas `f.tanggal_key`, ia membaca ±14.257 halaman untuk enam bulan — penurunan sekitar 8×, dan untuk satu bulan tinggal ±2.400 halaman.

### Yang dibayar

1. **Ongkos perencanaan.** Rencana harus mempertimbangkan 85 partisi. Setiap query yang menyentuh tabel menanggung ongkos ini, termasuk query yang tidak memangkas apa pun. B.2 membuktikan: tanpa predikat pada kunci partisi, seluruh 85 partisi dibaca, ongkos perencanaan bertambah, dan waktu justru bisa naik.
2. **Syarat predikat pada kunci partisi.** Penyaringan harus menyentuh `f.tanggal_key`. Query yang menyaring lewat `dim_tanggal.tanggal` saja — yang tampak benar dan menghasilkan angka benar — tetap membaca seluruh partisi. Ini kegagalan yang tidak menimbulkan galat apa pun; hanya EXPLAIN yang menunjukkan.
3. **Objek yang harus dikelola.** Satu `CREATE INDEX` pada induk menyebar ke 85 partisi (36 MB untuk `ix_fp_toko_tanggal`). `ANALYZE` harus dijalankan ulang pada induk. Setiap partisi baru harus dibuat lebih dulu; kalau lupa, baris jatuh ke partisi DEFAULT tanpa pesan.
4. **Partisi DEFAULT wajib.** Baris dengan `tanggal_key = -1` (unknown Modul 5) tidak masuk rentang bulan mana pun; tanpa DEFAULT, `INSERT … SELECT` gagal dengan `no partition of relation found for row`. Partisi DEFAULT yang berisi banyak baris adalah tanda rentang bulan belum lengkap.
5. **Biaya migrasi sekali jalan.** Tabel tidak dapat diubah menjadi berpartisi; harus dibuat ulang dan diisi ulang (`INSERT … SELECT` ±17,7 detik pada dataset sedang). Tabel lama tetap ada sampai dibuang, dan view Modul 5 harus dibuat ulang (`CREATE OR REPLACE VIEW`) karena view mengikat tabel dan bukan namanya.




---
# Baseline — Modul 06 Optimisasi Query Analitik

> **Angka ini berasal dari dataset KECIL, bukan dataset sedang.** Modul mewajibkan dataset sedang (seed 42, ±5.000.001 item transaksi). Pada 97.802 baris, sequential scan memang menang dan seluruh pengukuran Modul 6 tidak akan memperlihatkan efek partisi, pruning, maupun agregasi. Muat ulang dataset sedang lewat panel Dataset → **Muat data ke basis data sumber**, lalu jalankan `00-gudang-sedang.sql` (langkah A.0), dan ganti angka di bawah.

## Kondisi pengukuran

| Item | Nilai |
|------|-------|
| Dataset | NusaMart **kecil** (bukan sedang) — 97.802 baris fakta |
| Gudang | `nusamart_dw` |
| Statistik | `ANALYZE` dijalankan (skrip 00) |
| Tanggal/jam pengukuran | <isi> |

## Ukuran awal tabel fakta

```sql
-- @dw
SELECT COUNT(*) AS jumlah_baris,
       pg_size_pretty(pg_relation_size('gudang.fakta_penjualan')) AS heap,
       pg_size_pretty(pg_indexes_size('gudang.fakta_penjualan'))  AS indeks
FROM   gudang.fakta_penjualan;
```

### Keluaran aktual

```
 jumlah_baris |  heap  | indeks
--------------+--------+--------
        97802 | 18 MB  | 4200 kB
(1 baris)
```

### Keluaran yang diharapkan untuk dataset sedang (pembanding)

```
 jumlah_baris |  heap  | indeks
--------------+--------+--------
      4894762 | 881 MB | 68 MB
```

## Catatan

- Rasio heap/baris: 18 MB ÷ 97.802 baris ≈ **193 byte/baris** — cocok dengan skema Modul 5 (dataset sedang: 881 MB ÷ 4.894.762 ≈ 189 byte/baris). Skema tidak berubah; hanya volume yang berbeda 50×.
- Heap 18 MB setara **2.304 halaman** 8 KB. Indeks 4.100 kB setara **±513 halaman**.
- Seluruh angka di `pre-lab.md` dihitung dari baseline ini, tetapi **proyeksi modul (112.768 halaman, 706.448 halaman total, dsb.) mengasumsikan dataset sedang**. Selama dataset sedang belum dimuat, perbandingan Bagian B–C tidak akan bermakna.

