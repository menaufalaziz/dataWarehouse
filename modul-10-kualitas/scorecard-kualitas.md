# Scorecard Kualitas — Batch 2026-01-15

Status:

- **Lolos** — memenuhi target dan sudah diamankan oleh uji otomatis.
- **Perlu tindakan** — melanggar target; diperlukan keputusan atau perbaikan sumber.
- **Peringatan** — datanya benar, tetapi interpretasi angka perlu hati-hati.

Angka "sesudah" diambil setelah `karantina-subtotal.sql` dan `dbt build` ulang.

| Dimensi | Metrik | Target | Aktual | Status | Bukti |
|---|---|---:|---:|---|---|
| Completeness | `produk_key = -1` | 0% | 0,000% | Lolos | `profil-batch.txt` |
| Completeness | `toko_key = -1` | 0% | 0,000% | Lolos | `profil-batch.txt` |
| Completeness | `pelanggan_key = -1` (seluruh fakta) | ≤ 5% | 96,809% (99.435/102.713) | Perlu tindakan | `profil-batch.txt`, query verifikasi |
| Completeness | `pelanggan_key = -1` (batch 3) | ≤ 5% | 39,683% (1.552/3.911) | Perlu tindakan | `temuan-anomali.md` A6 |
| Completeness | Toko aktif mengirim | 240/240 | 39/240 (201 absen) | Perlu tindakan | `profil-batch.txt` A4 |
| Uniqueness | `produk_key` unik | 0 duplikat | 0 | Lolos | `unique_dim_produk_produk_key` |
| Uniqueness | Satu versi SCD aktif per produk | 0 duplikat | 0 | Lolos | `satu_versi_scd_aktif` |
| Uniqueness | Nomor struk per toko | 1 `transaksi_id` | 47 struk ganda, 47 transaksi ekstra | Perlu tindakan | `temuan-anomali.md` A3 |
| Validity | Nilai mustahil (qty/harga/diskon) | 0 baris | 0 | Lolos | `profil-batch.txt` |
| Validity | Harga wajar per produk | 0 outlier | 14 baris pada `86.349.410,00` (78,01% nilai batch) | Perlu tindakan | `temuan-anomali.md` A2 |
| Validity | `sistem_asal` dikenal | 100% | 100% (`oltp`) | Lolos | `accepted_values_fct_penjualan_sistem_asal` |
| Consistency | Subtotal = hitungan, **sebelum** | 0 baris | 39 baris (batch 3), 101 seluruh batch | Perlu tindakan | `profil-batch.txt` A1 |
| Consistency | Subtotal = hitungan, **sesudah** | 0 baris | 0 baris | Lolos | `subtotal_konsisten`, `verify-after` |
| Consistency | Total mart = total fakta | selisih 0 | `0,00` | Lolos | `total_penjualan_konsisten` |
| Integrity | Fakta tanpa dimensi | 0 baris | 0 | Lolos | `profil-batch.txt` |
| Integrity | Fakta memakai versi SCD salah | 0 baris | 0 | Lolos | `profil-batch.txt` |
| Timeliness | Transaksi >3 hari sesudah kejadian | 0 baris | 145 baris | Peringatan | `keterlambatan_batch` (WARN 145) |
| Timeliness | Baris sumber belum ter-staging | 0 baris | 101 transaksi (2025-12-26 … 2026-01-05) | Peringatan | `profil-batch.txt` A5 |
| Rekonsiliasi | Baris: selisih terpenuhi penjelasan | 39 = 39 | 39 = 39 + 0 + 0 + 0 | Lolos | `hasil-rekonsiliasi.txt` |
| Rekonsiliasi | Nilai: selisih terpenuhi penjelasan | 4.209.533,64 | 4.209.533,64 dari karantina | Lolos | `hasil-rekonsiliasi.txt` |
| Otomasi | `dbt test --store-failures` akhir | 0 error | 23 PASS, 1 WARN, 0 ERROR | Lolos | `hasil-uji-sesudah-karantina.txt` |

## Ringkasan

| Status | Jumlah metrik | Dimensi yang terdampak |
|---|---:|---|
| Lolos | 12 | completeness (produk/toko), uniqueness (kunci & SCD), validity (nilai & sumber), consistency (sesudah), integrity, rekonsiliasi, otomasi |
| Perlu tindakan | 6 | completeness (pelanggan & toko), uniqueness (struk), validity (harga), consistency (sebelum) |
| Peringatan | 2 | timeliness |

## Catatan interpretasi

1. **Konsistensi sudah pulih, tetapi akar masalah belum hilang di sumber.** Uji lulus karena transaksi buruk dikarantina, bukan karena `subtotal` sumber diperbaiki. Baris yang dikarantina masih menyimpan nilai asli di `baris_asli`.
2. **Dua anomali terbesar belum ditangani.** Harga 1.000× menyumbang 78,01% nilai batch dan struk ganda menyumbang `4.058.422,27`. Keduanya tidak masuk karantina karena ambang dan keputusan duplikat belum ditetapkan.
3. **Pelanggan unknown bukan kegagalan ETL.** Sumber memang tidak mencatat `member_id` pada sebagian besar riwayat; metrik ini mengukur keterbatasan sumber, bukan salah transformasi.
4. **Keterlambatan sengaja tidak dijadikan error.** Membuang baris terlambat akan menghilangkan transaksi yang benar. Pengguna cukup diberi tahu bahwa angka lama dapat direvisi.

## Rekomendasi urutan perbaikan

1. Tetapkan ambang harga wajar per produk dan karantina 14 baris A2.
2. Tetapkan aturan struk duplikat dan karantina 47 salinan A3.
3. Perbaiki pencatatan `member_id` di POS untuk menurunkan unknown pelanggan.
4. Tambahkan SLA pengiriman harian untuk 201 toko yang absen.
5. Tutup jendela keterlambatan 3–15 hari sebelum angka harian dinyatakan final.
