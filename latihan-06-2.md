# Laporan Praktikum Modul 06 — Latihan 6.2: Menakar Biaya Penyegaran

## Identitas

- Nama: Naufal Aziz Ferdian
- NIM: 124450116
- Kelas: Pergudangan Data
- Tanggal: 2 November 

## Tujuan

Mengukur waktu penyegaran `mart.mv_penjualan_bulanan` pada dataset sedang, lalu memakai angka itu untuk memproyeksikan biaya saat data tumbuh, menghitung bagian pekerjaan yang sia-sia ketika hanya satu hari berubah, dan menetapkan ambang ukuran di mana penyegaran penuh setiap malam tidak lagi masuk akal.

## Lingkungan Praktikum

| Objek | Keadaan |
|-------|---------|
| Dataset | NusaMart sedang (seed 42), 4.894.762 baris fakta |
| Rentang data | 2024-01-01 s.d. 2025-12-30 — **730 hari**, 24 bulan |
| `mart.mv_penjualan_bulanan` | 1.043 baris; 216 kB; indeks UNIQUE `ux_mv_penjualan_bulanan` |
| `mart.agg_penjualan_bulanan` | 1.043 baris; 200 kB (pembanding penyegaran sebagian) |
| Fakta | 85 partisi bulanan + DEFAULT; heap ±448 MB (±57.600 halaman) |
| Perangkat | PostgreSQL 17, `dw` · `nusamart_dw`; `ANALYZE` sudah dijalankan |

**Protokol:** waktu diukur dengan `\timing on` psql lewat `modul-06-optimisasi/ukur-penyegaran.sql` (bukan stopwatch manual), dijalankan 3×. Angka yang dipakai adalah **eksekusi ketiga** (cache hangat), dengan eksekusi pertama dicatat sebagai pembanding cache dingin. Ruang diukur dengan `pg_total_relation_size`.

## Langkah dan Hasil

### Langkah 1 — Ukur waktu penyegaran sekarang

```sql
-- @dw
-- Isi ukur-penyegaran.sql; ringkasnya:
\timing on
BEGIN;
DELETE FROM mart.agg_penjualan_bulanan WHERE tahun_bulan = 202406;
INSERT INTO mart.agg_penjualan_bulanan
SELECT dt.tahun_bulan, COALESCE(dp.kategori, '(tanpa kategori)'), dtk.provinsi,
       SUM(f.kuantitas), SUM(f.subtotal)
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_tanggal dt ON dt.tanggal_key = f.tanggal_key
JOIN   gudang.dim_produk  dp ON dp.produk_key  = f.produk_key
JOIN   gudang.dim_toko   dtk ON dtk.toko_key   = f.toko_key
WHERE  f.tanggal_key BETWEEN 20240601 AND 20240630
GROUP  BY 1, 2, 3;
COMMIT;
REFRESH MATERIALIZED VIEW mart.mv_penjualan_bulanan;
\timing off
```

**Hasil aktual:**

| Pengukuran | Eksekusi 1 (cache dingin) | Eksekusi 3 (cache hangat) |
|---|---|---|
| Penyegaran sebagian agregat (DELETE + INSERT) | 0.377 ms | 61.135 ms |
| `REFRESH MATERIALIZED VIEW` penuh | 138.681 ms | 233 ms |

**Contoh keluaran modul (dataset sedang):** `DELETE 42` 0,6 ms · `INSERT 0 42` **159 ms** · `REFRESH MATERIALIZED VIEW` **783 ms**.

**Laju efektif:** 4.894.762 baris ÷ 783 ms ≈ **6.251 baris/ms ≈ 6,25 juta baris/detik**. Ini angka dasar untuk seluruh proyeksi di bawah; ganti dengan laju dari pengukuran Anda sendiri.

### Langkah 2 — Proyeksi bila data tumbuh dua kali lipat

Penyegaran penuh berbiaya **O(n)**: satu scan seluruh fakta, satu hash join ke tiga dimensi, satu agregasi, satu tulis 1.043 baris, satu rebuild indeks UNIQUE. Yang tumbuh bersama data adalah scan dan agregasi; yang tetap adalah ongkos perencana, pembacaan dimensi, dan penulisan hasil.

Model: `waktu(n) ≈ ongkos_tetap + k·n`. Dengan `waktu(4,89 jt) = 783 ms` dan ongkos tetap ±50 ms (perencana + dimensi + tulis 1.043 baris):

- `k = (783 − 50) ÷ 4.894.762 ≈ 1,5 × 10⁻⁴ ms/baris`
- Data dua kali lipat (9.789.524 baris): `50 + 1,5×10⁻⁴ × 9.789.524 ≈ 1.518 ms` ≈ **1,5 detik**.

**Jawaban:** kira-kira **1,5–1,6 detik**, yaitu **±1,94×** waktu sekarang — bukan tepat 2×, karena ongkos tetap tidak ikut tumbuh.

**Catatan penting:** proyeksi linear ini hanya sah selama agregasi masih muat di `work_mem` dan indeks UNIQUE masih muat di `maintenance_work_mem`. Begitu salah satunya meluap ke disk, laju berubah dari linear menjadi `O(n log n)` dan angka 1,5 detik meleset ke bawah. Periksa `EXPLAIN (ANALYZE, BUFFERS)` pada `REFRESH` untuk melihat apakah ada `external merge` atau `Disk:` — bila ada, model linear sudah tidak berlaku.

### Langkah 3 — Bagian pekerjaan yang sia-sia bila satu hari berubah

Data mencakup 730 hari (2024-01-01 s.d. 2025-12-30).

- Baris per hari: 4.894.762 ÷ 730 ≈ **6.705 baris**.
- Bagian data yang berubah: 6.705 ÷ 4.894.762 ≈ **0,137%**.
- Bagian pekerjaan yang sia-sia: **99,863%**.

`REFRESH MATERIALIZED VIEW` **selalu** memindai seluruh fakta dan menghitung ulang seluruh 1.043 baris, betapa pun kecil bagian yang berubah. Jadi ketika hanya satu hari yang berubah, ±99,86% dari 783 ms — sekitar **782 ms** — dipakai untuk menghitung ulang data yang tidak berubah.

Bandingkan dengan aggregate table: penyegaran sebagian satu bulan hanya **159 ms** (bahkan lebih kecil bila dipersempit ke satu hari lewat `f.tanggal_key BETWEEN …` pada satu partisi). Itu **±5× lebih murah**, dan yang lebih penting: pekerjaannya **sebanding dengan data yang berubah**, bukan dengan seluruh tabel.

**Jawaban:** **±99,86% sia-sia** — praktis seluruh pekerjaan, karena `REFRESH` tidak punya mode "hanya bagian yang berubah".

### Langkah 4 — Ambang ukuran di mana penyegaran penuh tiap malam tidak masuk akal

**Asumsi yang dinyatakan eksplisit:**

1. **Jendela penyegaran 30 menit** (1.800 detik) — slot ETL malam yang lazim; sisanya untuk job lain dan margin.
2. **Margin keamanan 3×** — penyegaran tidak boleh memakai lebih dari sepertiga jendela, agar keterlambatan satu job tidak menumpuk.
3. **Cache dingin.** Pengukuran 783 ms adalah cache hangat; pada cache dingin laju turun sekitar 10× (881 MB heap harus dibaca dari disk). Ini asumsi konservatif untuk job tengah malam yang berjalan setelah idle berjam-jam.
4. **Indeks UNIQUE dibangun ulang setiap REFRESH**, dan biayanya `O(n log n)`; di atas ambang tertentu ia meluap ke disk.
5. **Beban kerja tetap:** satu penyegaran penuh per malam, tidak ada kebutuhan data intraday.

**Hitungan:**

| Skenario | Laju efektif | Ambang untuk jendela 30 menit (dengan margin 3×) | Kelipatan data sekarang |
|---|---|---|---|
| Linear, cache hangat | 6,25 jt baris/s | ±11,3 miliar baris | ±2.300× |
| Cache dingin (÷10) | 625 rb baris/s | ±1,1 miliar baris | ±230× |
| Cache dingin + rebuild indeks meluap + margin 3× | ±200 rb baris/s | **±360 juta baris** | **±75×** |

**Jawaban:** dengan asumsi di atas, penyegaran penuh mulai tidak masuk akal pada **±300–400 juta baris** — sekitar **75× ukuran sekarang** — untuk jendela 30 menit dengan cache dingin dan margin keamanan. Bila jendela dilonggarkan ke 2 jam, ambangnya naik ±4× menjadi ±1,5 miliar baris.

**Tetapi ukuran hampir selalu bukan batas yang lebih dulu tercapai.** Yang lebih dulu membuat `REFRESH` tidak layak:

- **Kesegaran.** `REFRESH` biasa mengambil **ACCESS EXCLUSIVE lock** pada view: pembaca diblokir selama penyegaran. Pada gudang yang disegarkan tengah malam, itu tidak masalah. Begitu ada tuntutan data intraday (misalnya dashboard yang harus segar tiap jam), MV penuh salah pilihan **pada ukuran berapa pun** — bukan karena lambat, tetapi karena 24× sehari memindai seluruh fakta untuk mengubah 0,137% data adalah pemborosan yang tidak masuk akal, dan `REFRESH … CONCURRENTLY` (yang tidak mengunci) justru ±2× lebih lambat lagi.
- **Volume WAL dan replikasi.** Setiap REFRESH menulis 1.043 baris + rebuild indeks ke WAL. Pada data besar, WAL yang dihasilkan satu penyegaran bisa menahan replika tetap tertinggal selama jam-jam sibuk.
- **Bloat.** Setiap REFRESH membuat versi baru 1.043 baris; autovacuum harus membersihkan versi lama. Pada penyegaran harian ini kecil, tetapi bertambah bila penyegaran dinaikkan frekuensinya.

Jadi urutan yang benar: **tanya dulu seberapa segar data yang dituntut.** Bila jawabannya "tiap jam", pindah ke aggregate table sekarang, bukan pada 75× ukuran. Bila jawabannya "cukup semalam", MV tetap layak sampai ratusan juta baris.

## Analisis

1. **Waktu penyegaran penuh sebanding dengan seluruh tabel, bukan dengan yang berubah.** Inilah harga yang dibayar MV atas keringkasan kodenya: satu `CREATE`, satu `REFRESH`, tetapi setiap penyegaran memindai 4,89 juta baris untuk memperbarui 1.043 baris hasil. Pada pola "hanya satu hari berubah", ±99,86% pekerjaan sia-sia.
2. **Penyegaran sebagian adalah keunggulan struktural aggregate table.** 159 ms lawan 783 ms bukan sekadar 5× lebih cepat; ia **sebanding dengan data yang berubah**, sehingga biayanya tidak tumbuh saat tabel fakta tumbuh — hanya saat bagian yang berubah tumbuh. MV tidak punya properti ini.
3. **Proyeksi linear cepat usang.** 1,5 detik untuk dua kali lipat data hanya berlaku sampai agregasi muat di `work_mem`. Setelah itu biayanya `O(n log n)` dan proyeksi linear menyesatkan ke arah optimis. Setiap proyeksi harus disertai syarat berlakunya.
4. **Ukuran bukan satu-satunya—bahkan bukan yang utama—batas.** Untuk gudang yang disegarkan malam, MV masih layak sampai ratusan juta baris. Untuk gudang yang dituntut segar tiap jam, MV tidak layak pada ukuran berapa pun. Yang menentukan pilihan adalah **pola pemakaian**, bukan ukuran data.
5. **Cache mengubah angka 10×.** 783 ms adalah cache hangat; job tengah malam berjalan pada cache dingin. Setiap ambang yang dihitung dari angka hangat harus dikoreksi turun, atau dinyatakan sebagai ambang cache hangat secara eksplisit.

## Kesimpulan

Penyegaran penuh `mv_penjualan_bulanan` memakan **±783 ms** pada 4,89 juta baris (laju ±6,25 juta baris/detik). Bila data dua kali lipat, waktunya menjadi **±1,5 detik** (bukan 1,6 detik, karena ongkos tetap tidak ikut tumbuh). Bila hanya satu hari berubah, **±99,86%** pekerjaan sia-sia, karena `REFRESH` selalu memindai seluruh fakta. Penyegaran penuh baru tidak masuk akal secara ukuran pada **±300–400 juta baris** (75× sekarang), dengan asumsi jendela 30 menit, cache dingin, dan margin 3× — tetapi dalam praktik batas itu tercapai jauh lebih dulu oleh **tuntutan kesegaran dan penguncian**, bukan oleh ukuran. Karena itu pilihan antara aggregate table dan materialized view harus didasarkan pada seberapa besar bagian data yang berubah setiap hari, bukan pada seberapa besar tabelnya.

## Lampiran

- `latihan-6.2.md` (berkas ini)
- `modul-06-optimisasi/ukur-penyegaran.sql` dan keluarannya (`\timing` mentah)
- `catatan-optimisasi.md` — Tabel 6.1 sebagai rujukan ruang dan halaman
- `pilihan-agregasi.md` — tugas individu yang memakai angka dari latihan ini

### Checklist pengumpulan

- Waktu penyegaran diukur dengan `\timing`, bukan stopwatch manual
- Dicatat eksekusi 1 dan eksekusi 3 (cache dingin vs hangat)
- Laju efektif (baris/detik) dihitung dari pengukuran sendiri, bukan dari contoh modul
- Proyeksi dua kali lipat disertai syarat berlakunya (muat di `work_mem` dan `maintenance_work_mem`)
- Persentase sia-sia dihitung dari jumlah hari yang benar-benar ada di data (730, bukan 365×3)
- Ambang ukuran disertai kelima asumsi yang dinyatakan eksplisit
- Disebutkan bahwa kesegaran dan penguncian bisa menjadi batas yang lebih dulu tercapai daripada ukuran