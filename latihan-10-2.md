# Latihan Modul 10 — Latihan 10.2: Membuat uji yang lolos padahal data salah

## Identitas

- Nama: Naufal Aziz Ferdian
- NIM: 124450116
- Kelas: Pergudangan Data
- Tanggal: 30 November 2026
- Latihan: 10.2 — Membuat uji yang lolos padahal data salah

## Tujuan

1. Menulis satu uji yang **lulus** walaupun batch `2026-01-15` jelas bermasalah.
2. Menjelaskan mengapa uji itu lolos dan anomali apa yang luput.
3. Memperbaiki uji agar anomali tersebut tertangkap.
4. Menarik pelajaran tentang uji yang selalu lulus.

## Lingkungan Praktikum

| Komponen | Keterangan |
|---|---|
| Basis data | `localhost:5434`, `nusamart_dw` |
| Objek yang diuji | `staging.penjualan_gabungan`, `batch_id = 3` |
| Konvensi uji singular dbt | Query **mengembalikan baris yang melanggar**; uji lulus beda 0 baris |
| Anomali yang dipakai | 39 baris dengan `subtotal ≠ kuantitas × harga − diskon` |
| Keluaran query | `latihan-10-2-hasil.sql.txt` |

## Langkah dan Hasil

### 1. Uji yang lolos padahal data salah

Versi dbt (`tests/uji_transaksi_id_ada.sql` — **contoh uji yang salah**):

```sql
{{ config(severity='error') }}

-- Uji ini mengembalikan baris yang MELANGGAR aturan.
SELECT transaksi_id
FROM   {{ ref('stg_penjualan') }}
WHERE  batch_id = 3
  AND  transaksi_id IS NULL
```

Query yang dijalankan untuk membuktikan hasilnya:

```sql
SELECT COUNT(*) AS baris_melanggar
FROM   staging.penjualan_gabungan
WHERE  batch_id = 3
  AND  transaksi_id IS NULL;
```

Hasil:

```text
 baris_melanggar
-----------------
               0
```

Uji dinyatakan **PASS**. Padahal batch yang sama memuat 39 transaksi dengan subtotal salah dan 14 transaksi dengan harga 1.000×.

### 2. Mengapa uji itu lolos?

Karena `transaksi_id` sudah dijamin terisi oleh pipeline dan oleh struktur tabel. Pertanyaan "ada transaksi tanpa id?" hampir mustahil terjadi pada data ini. Uji itu memeriksa hal yang sudah dipastikan benar di hulu, dan tidak pernah menyentuh kolom yang sebenarnya bermasalah (`subtotal`, `harga_satuan`, `kuantitas`, `diskon`).

Dalam istilah praktikum: uji ini tidak **falsifiable**. Ia tidak punya cara untuk gagal pada anomali yang sedang dicari, jadi status hijaunya tidak membuktikan apa-apa tentang kualitas batch.

### 3. Anomali yang luput

```sql
SELECT COUNT(*) AS baris_melanggar,
       SUM(subtotal - ROUND(kuantitas*harga_satuan-diskon, 2))
         AS kelebihan_nilai
FROM   staging.penjualan_gabungan
WHERE  batch_id = 3
  AND  ROUND(kuantitas*harga_satuan-diskon, 2) <> ROUND(subtotal, 2);
```

Hasil:

```text
 baris_melanggar | kelebihan_nilai
-----------------+----------------
              39 |       841906.65
```

Contoh baris yang luput:

```text
 transaksi_id | produk_id | kuantitas | harga_satuan | diskon | subtotal  | hitungan
--------------+-----------+-----------+--------------+--------+-----------+----------
      1749558 |    137176 |     1.000 |     86349.41 |   0.00 | 107936.76 | 86349.41
      1749752 |    130143 |     1.000 |     86349.41 |   0.00 | 107936.76 | 86349.41
      1749849 |     57291 |     1.000 |     86349.41 |   0.00 | 107936.76 | 86349.41
      1749946 |     26775 |     1.000 |     86349.41 |   0.00 | 107936.76 | 86349.41
      1750043 |     71595 |     1.000 |     86349.41 |   0.00 | 107936.76 | 86349.41
```

Yang luput dari uji lemah di atas:

| Anomali | Besaran pada batch 3 |
|---|---:|
| Subtotal bukan hasil hitungan (prioritas utama) | 39 baris, kelebihan `841.906,65` |
| Harga satuan 1.000× | 14 baris, 78,01% nilai batch |
| Nomor struk ganda | 47 pasangan, `4.058.422,27` |
| Toko tidak mengirim | 201 dari 240 toko |

### 4. Uji yang diperbaiki

```sql
-- tests/subtotal_konsisten.sql (sudah dipakai di proyek Modul 10)
{{ config(severity='error') }}

SELECT transaksi_id,
       produk_id,
       kuantitas,
       harga_satuan,
       diskon,
       subtotal,
       ROUND(kuantitas * harga_satuan - diskon, 2) AS hitungan
FROM   {{ ref('stg_penjualan') }}
WHERE  batch_id = 3
  AND  ROUND(kuantitas * harga_satuan - diskon, 2) <> ROUND(subtotal, 2)
```

Hasil pada batch yang sama: **39 baris melanggar**, sehingga uji berstatus **FAIL** (`error`) dan mencegah angka tersebut dipakai. Uji ini sudah diterapkan di `modul-08-dbt/tests/subtotal_konsisten.sql`; sesudah karantina dan build ulang ia lulus karena barisnya dikeluarkan dari fakta.

Perbaikan kuncinya bukan pada sintaks, melainkan pada **objek yang diperiksa**: sekarang uji menanyakan pertanyaan yang benar-benar bisa dijawab "tidak" oleh data.

### 5. Uji yang gagal dan uji yang selalu lulus

| Bentuk uji | Contoh | Mengapa menyesatkan |
|---|---|---|
| Menanyakan hal yang dijamin struktur | `transaksi_id IS NULL` | Tidak pernah melanggar, jadi hijau terus |
| Membandingkan kolom dengan dirinya | `subtotal <> subtotal` | Selalu salah secara logika, tidak pernah berbunyi |
| Filter yang membuang batch bermasalah | `WHERE batch_id <> 3` | Anomali memang ada, tapi tidak pernah masuk pemeriksaan |
| Ambang terlalu longgar | `harga_satuan < 1.000.000.000` | Outlier `86.349.410` tetap lewat |
| Menyamakan "tidak ada baris" dengan "data bagus" | `COUNT(*) = 0` tanpa tahu apa yang dihitung | Hide anomaly karena query salah arah |

## Analisis

Uji yang selalu lulus berbahaya justru karena tampilannya meyakinkan: status hijau, log rapi, dashboard tenang. Padahal ia tidak melakukan pekerjaan apa pun. Uji semacam ini muncul ketika penulisnya mulai dari kolom yang mudah ditulis, bukan dari pertanyaan "apa yang bisa salah pada batch ini?".

Tiga pelajaran yang saya tarik:

1. **Uji harus bisa gagal.** Sebelum dipakai, jalankan terhadap data yang sudah diketahui buruk. Bila tetap lulus, uji itu tidak berguna.
2. **Tulis aturan bisnis, bukan ulang constraint.** `NOT NULL`, `PRIMARY KEY`, dan `FOREIGN KEY` sudah dijaga database. Uji dbt sebaiknya menangkap hal yang lolos constraint—seperti subtotal 1,25× atau harga 1.000×.
3. **Satu anomali, satu pertanyaan yang tajam.** Uji `subtotal_konsisten` hanya menanyakan satu hal, tetapi langsung menemukan 39 baris dan mendorong karantina. Uji yang kabur menemukan nol baris dan tidak mendorong tindakan apa pun.

Kaitannya dengan Latihan 10.1: memilih `error` untuk uji yang selalu lulus tidak membuat pipeline lebih disiplin. Yang terjadi adalah alarm yang tidak pernah berbunyi, sehingga tim merasa aman padahal 78% nilai batch berasal dari 14 baris harga 1.000×. Kualitas diukur dari kemampuan menemukan masalah, bukan dari banyaknya uji yang berwarna hijau.

## Kesimpulan

Uji `transaksi_id IS NULL` lolos pada batch 3 karena tidak ada satu pun baris tanpa `transaksi_id`; ia tidak pernah menyentuh kolom yang rusak. Anomali yang luput adalah 39 subtotal tidak konsisten (`841.906,65`), ditambah harga 1.000× dan struk ganda. Setelah diubah menjadi uji `subtotal = ROUND(kuantitas × harga − diskon, 2)`, anomali langsung tertangkap dan ditindaklanjuti dengan karantina.

Pelajaran utamanya: uji yang selalu lulus bukan bukti kualitas, melainkan bukti bahwa pertanyaan yang diajukan salah. Uji yang baik harus bisa gagal pada data yang buruk dan harus diuji dengan data buruk itu sebelum dipercaya.

## Lampiran

| Berkas | Isi |
|---|---|
| `latihan-10-2-hasil.sql.txt` | Query uji lemah, hitungan anomali, dan 5 contoh baris |
| `profil-batch.txt` | Profil lengkap batch 3 |
| `temuan-anomali.md` | Anomali A1, A2, dan A3 |
| `aturan-kualitas.md` | Daftar 24 uji dan severity |
| `modul-08-dbt/tests/subtotal_konsisten.sql` | Uji perbaikan yang dipakai |
| `karantina-subtotal.sql` | Tindak lanjut setelah uji gagal |
