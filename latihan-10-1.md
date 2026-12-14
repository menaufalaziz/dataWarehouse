# Latihan Modul 10 — Latihan 10.1: Menakar ambang yang tepat

## Identitas

- Nama: Naufal Aziz Ferdian
- NIM: 124450116
- Kelas: Pergudangan Data
- Tanggal: 30 November 2026
- Latihan: 10.1 — Menakar ambang yang tepat

## Tujuan

1. Menetapkan ambang penghentian pemuatan untuk uji completeness berdasarkan dampak bisnis.
2. Menghitung berapa kali pipeline akan berhenti jika ambang ditetapkan 1% selama sebulan terakhir.
3. Menjelaskan dampak penghentian yang terlalu sering terhadap disiplin tim dan memilih antara `error` dan `warn`.

## Lingkungan Praktikum

| Komponen | Keterangan |
|---|---|
| Basis data | `localhost:5434`, `nusamart_dw` |
| Tabel yang diukur | `gudang.fakta_penjualan` |
| Proksi "baris unknown" | `pelanggan_key = -1` |
| Jendela "sebulan terakhir" | `2025-12-16` sampai `2026-01-15` (30 hari berakhir pada tanggal batch) |
| Skenario soal | 3,2% baris fakta menunjuk baris unknown |
| Data aktual batch 3 | 39,683% unknown (1.552 dari 3.911 baris sesudah karantina) |
| Keluaran query | `latihan-10-1-hasil.sql.txt` |

## Langkah dan Hasil

### 1. Keputusan ambang untuk skenario 3,2%

Saya **tidak akan menghentikan pemuatan** pada angka 3,2%. Ambang yang saya pilih:

| Ambang | Tindakan | Alasan bisnis |
|---:|---|---|
| < 1% | lanjut tanpa alarm | Dampaknya terlalu kecil untuk mengubah keputusan sehari-hari |
| 1% – 5% | `warn`, lanjut | Perlu diketahui, tetapi sebagian besar transaksi masih bisa dipakai |
| > 5% | `error`, hentikan | Lebih dari 1 dari 20 transaksi tidak bisa dikaitkan ke pelanggan; program loyalitas dan promo mulai salah sasaran secara material |

Dengan 3,2%, kira-kira **3 dari 100 transaksi** tidak punya pelanggan yang dikenali. Artinya 97 transaksi tetap sah untuk dihitung omzet, dipantau stok, dan dilaporkan ke manajemen. Menghentikan seluruh pemuatan demi 3 transaksi yang kehilangan atribut pelanggan berarti menunda laporan penjualan dan keputusan pengisian stok seluruh toko. Kerugian karena laporan terlambat lebih besar daripada manfaat menunggu data pelanggan yang lengkap.

Baru di atas 5%—lebih dari satu dari dua puluh transaksi—kesalahan penargetan promo dan pelaporan loyalitas cukup sering terjadi sehingga pemuatan sebaiknya dihentikan sampai sumber memperbaiki pencatatan `member_id`.

### 2. Query frekuensi penghentian pada ambang 1%

```sql
WITH harian AS (
  SELECT tanggal_key,
         COUNT(*) AS baris,
         COUNT(*) FILTER (WHERE pelanggan_key = -1) AS unknown,
         ROUND(100.0 * COUNT(*) FILTER (WHERE pelanggan_key = -1)
               / COUNT(*), 3) AS persen
  FROM   gudang.fakta_penjualan
  WHERE  tanggal_key BETWEEN 20251216 AND 20260115
  GROUP  BY tanggal_key
)
SELECT tanggal_key, baris, unknown, persen,
       CASE WHEN persen > 1 THEN 'BERHENTI' ELSE 'jalan' END
         AS keputusan_ambang_1_persen
FROM   harian
ORDER  BY tanggal_key;

WITH harian AS (
  SELECT tanggal_key,
         ROUND(100.0 * COUNT(*) FILTER (WHERE pelanggan_key = -1)
               / COUNT(*), 3) AS persen
  FROM   gudang.fakta_penjualan
  WHERE  tanggal_key BETWEEN 20251216 AND 20260115
  GROUP  BY tanggal_key
)
SELECT COUNT(*) AS hari_ada_data,
       COUNT(*) FILTER (WHERE persen > 1) AS hari_berhenti_1_persen,
       COUNT(*) FILTER (WHERE persen > 5) AS hari_berhenti_5_persen,
       MIN(persen) AS persen_terendah,
       MAX(persen) AS persen_tertinggi
FROM   harian;
```

Hasil ringkas:

| tanggal_key | baris | unknown | persen | keputusan pada 1% |
|---:|---:|---:|---:|---|
| 20251216 … 20251230 | 91–193/hari | sama dengan baris | 100,000 | BERHENTI (15 hari) |
| 20260115 | 3.911 | 1.552 | 39,683 | BERHENTI (1 hari) |

```text
 hari_ada_data | hari_berhenti_1_persen | hari_berhenti_5_persen | persen_terendah | persen_tertinggi
---------------+------------------------+------------------------+-----------------+------------------
            16 |                     16 |                     16 |          39.683 |          100.000
```

**Jawaban:** pipeline akan berhenti **16 kali** selama sebulan terakhir, yaitu pada semua hari yang memiliki data. Tidak ada satu pun hari dengan unknown di bawah 1%.

Catatan cakupan: 2025-12-31 sampai 2026-01-14 tidak memiliki baris fakta, sehingga tidak dihitung sebagai "berhenti oleh uji unknown". Jika setiap tanggal dianggap wajib memiliki batch, 15 hari kosong itu adalah pelanggaran aturan *kedatangan batch*, yang merupakan uji berbeda. Menggabungkannya akan menghasilkan 31 hari berhenti, tetapi itu bukan jawaban untuk uji persentase unknown.

### 3. Perbandingan dengan ambang 5%

Pada data aktual, ambang 5% juga menghasilkan 16 penghentian, karena persentase terendah saja sudah 39,683%. Ini **bukan** bukti bahwa 5% terlalu ketat. Ini menunjukkan masalahnya bersistemik: sumber hampir tidak pernah mencatat `member_id`. Ambang 3,2% pada soal adalah skenario hipotetis; pada data lokal, 3,2% justru jauh lebih baik daripada kenyataan dan tidak akan menghentikan pipeline dengan aturan 5%.

## Analisis

### Dampak bisnis, bukan istilah teknis

Pertanyaan yang dipakai bukan "berapa persen baris rusak", melainkan "berapa sering keputusan bisnis menjadi salah karena pelanggan tidak dikenali".

- Pada 3,2%, omzet harian, jumlah unit terjual, dan stok toko tetap dapat dipercaya. Yang terganggu hanyalah laporan pelanggan: sebagian kecil pembeli tidak masuk daftar promo.
- Di atas 5%, satu dari dua puluh transaksi tidak punya wajah pelanggan. Program loyalitas menjadi tidak adil, promo bisa salah kirim, dan laporan "pelanggan terbaik" menjadi menyesatkan. Saat itulah biaya menunda laporan harian kalah dengan biaya mengambil keputusan berdasarkan data yang salah.

Itulah alasan saya menaruh `warn` di 1–5% dan `error` di atas 5%, bukan menaruh `error` di 1%.

### Disiplin tim bila pipeline terlalu sering berhenti

Dengan ambang 1%, pipeline berhenti 16 kali dalam 30 hari. Dampaknya pada tim:

1. **Alarm fatigue.** Status merah menjadi pemandangan harian, sehingga orang berhenti membaca alasannya.
2. **Workaround diam-diam.** Uji dinonaktifkan, ambang dinaikkan tanpa diskusi, atau baris ditandai "oke" agar pipeline jalan. Ini merusak kepercayaan pada seluruh sistem kualitas.
3. **SLA bisnis terlewat.** Laporan omzet dan stok terlambat; manajemen mulai meminta angka lewat Excel, sehingga gudang kehilangan peran sebagai satu sumber kebenaran.
4. **Akar masalah tertunda.** Energi tim habis untuk memadamkan alarm berulang, bukan memperbaiki pencatatan `member_id` di POS.
5. **Uji kehilangan makna.** Bila `error` dipakai untuk hal yang belum cukup material, maka `error` tidak lagi berarti "jangan pakai angka ini".

Karena itu `error` harus **jarang dan dapat ditindaklanjuti**. Untuk kondisi yang perlu diketahui tetapi tidak mengubah keputusan utama, gunakan `warn`. Pada data lokal, 16 penghentian memang benar secara aturan, tetapi jumlah itu juga merupakan sinyal bahwa penyebabnya harus diperbaiki di sumber—bukan sekadar diturunkan ambangnya sampai alarm hilang.

## Kesimpulan

Untuk skenario 3,2%, saya memilih ambang **error 5%** dan **warn 1%**: pemuatan tetap berjalan, dengan catatan bahwa pelanggan perlu diperbaiki. Ambang 1% akan menghentikan pipeline **16 kali** dalam sebulan terakhir pada data yang ada, karena seluruh hari dengan data memiliki unknown antara 39,683% dan 100%. Penghentian sesering itu melemahkan disiplin tim bila tidak sebanding dengan dampak bisnis; oleh karena itu severity `error` dicadangkan untuk pelanggaran yang benar-benar membuat angka tidak layak dipakai, sedangkan `warn` dipakai untuk pemantauan.

## Lampiran

| Berkas | Isi |
|---|---|
| `latihan-10-1-hasil.sql.txt` | Query dan keluaran lengkap 16 hari |
| `profil-batch.txt` | Profil unknown keseluruhan dan per batch |
| `temuan-anomali.md` | Anomali A6 — pelanggan unknown |
| `scorecard-kualitas.md` | Metrik completeness dan statusnya |
| `aturan-kualitas.md` | Kebijakan `error` versus `warn` |
