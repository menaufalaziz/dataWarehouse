# Temuan Anomali Batch 2026-01-15

Sumber angka: `profil-batch.txt`, `probe` SQL pada `staging.penjualan_gabungan`, `gudang.fakta_penjualan`, dan `dbt_mart.fct_penjualan`. Profiling dijalankan **sebelum** karantina, sehingga angka "sebelum" menggambarkan keadaan asli batch.

## Ringkasan profil batch

| Batch | Baris | Toko | Produk | Rata harga | Rata kuantitas | Total nilai | Rentang tanggal |
|---:|---:|---:|---:|---:|---:|---:|---|
| 0 | 99.893 | 240 | 76.484 | 160.946,61 | 2,001 | 31.349.274.870,02 | 2024-01-01 … 2025-12-30 |
| 1 | 1.430 | 212 | 1.301 | 162.330,34 | 3,127 | 698.433.772,66 | 2024-06-05 … 2024-06-15 |
| 3 | 3.950 | 39 | 3.864 | 392.091,90 | 1,000 | 1.549.604.924,41 | 2026-01-15 … 2026-01-15 |

Batch 3 menyimpang pada hampir setiap kolom ringkasan: harga rata-rata 2,44× batch 0, kuantitas rata-rata turun menjadi 1,000, dan hanya 39 dari 240 toko yang mengirim. Enam temuan berikut diurutkan berdasarkan dampaknya.

---

## A1. Subtotal tidak sama dengan hitungan (consistency) — **dikarantina**

```sql
SELECT COUNT(*), SUM(subtotal - ROUND(kuantitas*harga_satuan-diskon,2))
FROM staging.penjualan_gabungan
WHERE batch_id=3
  AND ROUND(kuantitas*harga_satuan-diskon,2) <> ROUND(subtotal,2);
```

| Fakta | Nilai |
|---|---:|
| Baris tidak konsisten di batch 3 | 39 dari 3.950 (0,986%) |
| Pola nilai | `kuantitas=1`, `harga_satuan=86.349,41`, `diskon=0`, `subtotal=107.936,76` |
| Hitungan yang benar | `86.349,41` |
| Kelebihan nilai per baris | `21.587,35` (= 25%) |
| Kelebihan nilai batch 3 | `841.906,65` |
| Seluruh batch (0, 1, 3) | 101 transaksi, kelebihan `5.090.454,62` |

`subtotal` bukan `kuantitas × harga − diskon`, dan polanya identik pada 39 baris: faktor pengali 1,25 yang konsisten. Constraint `CHECK` biasa tidak menangkap ini karena ketiga kolomnya sah secara individu.

Catatan: berkas CSV memuat 40 baris dengan pola yang sama, tetapi satu di antaranya (`transaksi_id = 1751110`, tanggal `2025-12-27`) berada di luar jendela batch `2026-01-15`, sehingga tidak masuk staging. Ini membuktikan filter tanggal batch bekerja, sekaligus menunjukkan cacat yang sama juga ada di luar batch.

**Tindakan:** 101 transaksi dikarantina oleh aturan `subtotal_konsisten` (`karantina-subtotal.sql`), lalu dikeluarkan dari fakta. Sesudah perbaikan, 0 baris tidak konsisten tersisa di fakta.

---

## A2. Harga satuan 1.000× harga normal (validity/accuracy) — **belum dikarantina**

```sql
SELECT COUNT(*), MIN(harga_satuan), MAX(harga_satuan)
FROM staging.penjualan_gabungan
WHERE batch_id=3 AND harga_satuan > 1000000;
```

| Fakta | Nilai |
|---|---:|
| Baris dengan `harga_satuan = 86.349.410,00` | 14 |
| Total nilai 14 baris itu | `1.208.891.740,00` |
| Pangsa terhadap total nilai batch 3 | **78,01%** |
| Irisan dengan A1 | 0 baris |
| Irisan dengan A3 | 0 baris |

Pola `86.349.410,00` adalah `86.349,41 × 1000` — sama dengan harga pada A1, tetapi dikalikan seribu. subtotal ke-14 baris ini **konsisten** dengan harganya, sehingga lolos uji A1; inilah sebabnya rata-rata harga batch 3 melonjak menjadi `392.091,90`. Dampaknya jauh lebih besar daripada A1: 78% dari seluruh nilai batch berasal dari 0,35% baris.

**Tindakan:** belum dikarantina karena belum ada aturan ambang harga per produk yang disepakati. Direkomendasikan aturan `harga_terlalu_jauh_dari_median_produk` dengan severity `error`.

---

## A3. Nomor struk ganda dengan transaksi berbeda (uniqueness) — **belum dikarantina**

```sql
SELECT nomor_struk, COUNT(*) baris, COUNT(DISTINCT transaksi_id) transaksi
FROM staging.penjualan_gabungan
WHERE batch_id=3
GROUP BY nomor_struk
HAVING COUNT(DISTINCT transaksi_id) > 1;
```

| Fakta | Nilai |
|---|---:|
| Struk dengan ≥2 `transaksi_id` | 47 |
| Baris/transaksi yang terlibat | 94 |
| Transaksi ekstra (pengganda) | 47 |
| Nilai pengganda | `4.058.422,27` |
| Contoh | `ST00090001` → `1749501` dan `2249501`, toko/produk/subtotal sama persis |

Id duplikat selalu lebih besar `500.000` dari id aslinya. Kunci gudang tetap unik karena `transaksi_id` berbeda, sehingga constraint tidak menolak; tanpa pemeriksaan nomor struk, transaksi ini dihitung dua kali. Irisan dengan A1 dan A2 adalah 0, jadi ini cacat mandiri.

**Tindakan:** belum dikarantina. Direkomendasikan aturan `nomor_struk_unik_per_toko` dengan severity `error` dan karantina salinan ber-id lebih besar.

---

## A4. 201 toko tidak mengirim data sama sekali (completeness) — **tidak dapat dikarantina**

Anomali ini paling mudah luput: toko yang tidak mengirim tidak menghasilkan baris, sehingga tidak terlihat oleh uji apa pun atas isi tabel. Ia hanya muncul dengan membandingkan batch terhadap `gudang.dim_toko`.

| Fakta | Nilai |
|---|---:|
| Toko terdaftar (selain `-1`) | 240 |
| Toko mengirim di batch 3 | 39 |
| Toko absen | 201 |
| Total rata-rata historis toko absen | ±47.377 baris per batch |

Toko seperti TK0166 (rata-rata 518 baris) dan TK0219 (477 baris) tidak muncul sama sekali di batch 3. Tidak ada baris yang salah di dalam tabel; yang hilang adalah seluruh himpunan baris.

**Tindakan:** tidak bisa diselesaikan dengan karantina. Perlu rekonsiliasi daftar toko aktif terhadap jumlah struk yang diterima dan SLA pengiriman harian.

---

## A5. Keterlambatan data (timeliness) — **uji `warn`**

Dua gejala terpisah:

| Gejala | Nilai |
|---|---:|
| Fakta batch 1 dengan transaksi >3 hari sebelum tanggal batch | 145 baris |
| — 142 baris bertanggal `2024-06-11` (4 hari) | 142 |
| — 3 baris bertanggal `2024-06-05` (10 hari) | 3 |
| Transaksi di sumber `2025-12-26 … 2026-01-05` yang belum masuk staging saat batch 3 | 101 transaksi (9–10 per hari) |

Batch harian mengambil transaksi menurut tanggal kejadian. Transaksi yang baru masuk ke sumber sesudah jendela tanggalnya lewat tidak pernah terambil oleh batch tersebut. Akibatnya, angka hari lama berubah saat batch baru dijalankan.

**Tindakan:** dibiarkan sebagai `warn`. Barisnya benar dan tetap disimpan pada tanggal kejadiannya; yang perlu diketahui pengguna adalah angka historis bersifat preliminary sampai jendela keterlambatan ditutup.

---

## A6. Pelanggan tidak dapat dipetakan (completeness) — **dipantau**

| Lingkup | Unknown dari total | Persentase |
|---|---:|---:|
| Seluruh fakta, sebelum karantina | 99.709 / 103.046 | 96,797% |
| Seluruh fakta, sesudah karantina | 99.435 / 102.713 | 96,809% |
| Batch 3 saja | 1.552 / 3.911 | 39,683% |

Sebagian besar riwayat memang tidak memiliki `member_id`, sehingga 100% unknown pada hampir semua tanggal lama adalah kondisi sumber, bukan kerusakan batch. Yang menarik, batch 3 justru lebih baik (39,683%), tetapi masih hampir 60% transaksi tidak dapat dihubungkan ke pelanggan.

**Tindakan:** tidak dikarantina — menolak transaksi hanya karena `pelanggan_key = -1` akan menghapus sebagian besar penjualan. Diperlukan perbaikan pencatatan `member_id` di POS.

---

## Pemeriksaan yang **tidak** menemukan anomali

| Pemeriksaan | Hasil |
|---|---:|
| `kuantitas <= 0`, `harga_satuan <= 0`, `diskon < 0`, `diskon > nilai` | 0 baris |
| Fakta tanpa baris dimensi produk | 0 baris |
| Fakta yang menunjuk versi SCD di luar masa berlaku | 0 baris |
| Lebih dari satu versi aktif per produk | 0 produk |
| Total mart vs total fakta | selisih `0,00` |

Artinya, masalah utama batch ini bukan relasi rusak atau nilai mustahil, melainkan aritmetika subtotal, duplikasi logik, skala harga, cakupan toko, dan ketepatan waktu.

## Prioritas penanganan

1. **A1** — sudah dikarantina; pengaman permanen ada pada `tests/subtotal_konsisten.sql`.
2. **A2** — dampak nilai terbesar; perlu aturan ambang harga.
3. **A3** — perlu aturan unik nomor struk dan karantina salinan.
4. **A4** — perlu SLA/rekonsiliasi daftar toko.
5. **A5** — sudah dipantau sebagai `warn`, bukan `error`.
6. **A6** — perbaikan proses sumber, bukan ETL.
