# Laporan Praktikum Modul 08 - Penelusuran Angka dan Analisis

## Identitas

| | |
|---|---|
| **Nama** | Naufal Aziz Ferdian |
| **NIM** | 124450116 |
| **Kelas** | RC |
| **Tanggal** | 18 November 2026 |

## Tujuan

Menelusuri satu angka dari mart sampai ke baris sumber secara naratif (lineage), membuktikan setiap langkah dengan query, menjelaskan transformasi yang terjadi, mengidentifikasi batch pemuatan melalui audit dimension, serta menjawab tiga pertanyaan analisis terkait praktik dbt.

## Lingkungan Praktikum

- **DBMS:** PostgreSQL 17
- **Perkakas:** dbt Core 1.11.15, Studio Data (Gudang), Terminal
- **Angka yang ditelusuri:** `subtotal = 182073.96` pada `transaksi_id` 10241, `produk_key` 183655, sumber `barat`

---

## Langkah dan Hasil

### 1. Angka yang Dipilih

Saya memilih angka subtotal sebesar **182073.96** pada transaksi_id **10241** (nomor struk `RC00010241`), khususnya untuk baris dengan produk_key **183655** dari sistem **barat**. Angka ini bukan hasil agregasi, melainkan nilai satu baris fakta di `dbt_mart.fct_penjualan` (grain: satu produk per baris struk).

**Query pembuktian di fakta:**

```sql
SELECT f.transaksi_id, f.nomor_struk, f.produk_key, f.sistem_asal, f.subtotal,
       f.audit_key, a.batch_id, a.sumber, a.waktu_muat, a.status_mutu
FROM dbt_mart.fct_penjualan f
JOIN dbt_mart.dim_audit a ON a.audit_key = f.audit_key
WHERE f.transaksi_id = 10241
  AND f.sistem_asal = 'barat'
  AND f.produk_key = 183655;
```

**Hasil:** ditemukan 1 baris dengan `subtotal = 182073.96` dan `audit_key = 6`.

### 2. Jalur Lineage (Mundur)

#### Lapis 1: `dbt_mart.fct_penjualan`

Model fakta akhir. Nilai `subtotal = 182073.96` tersimpan di sini.

#### Lapis 2: `dbt_staging.stg_penjualan`

View staging yang menyaring transaksi BATAL dan menyeragamkan nama kolom.

```sql
SELECT transaksi_id, produk_id, subtotal
FROM dbt_staging.stg_penjualan
WHERE transaksi_id = 10241
  AND sistem_asal = 'barat'
  AND produk_id = 1003653;
```

**Hasil:** `subtotal = 182073.96` (sama).

#### Lapis 3: `staging.penjualan_gabungan`

Tabel staging fisik hasil pipeline ETL Modul 7.

```sql
SELECT transaksi_id, produk_id, subtotal
FROM staging.penjualan_gabungan
WHERE transaksi_id = 10241
  AND sumber = 'barat'
  AND produk_id = 1003653;
```

**Hasil:** `subtotal = 182073.96` (sama).

#### Lapis 4: Sistem Sumber (`src_barat`)

Database operasional asli, tabel `sales_header` dan `sales_line`.

```sql
SELECT h.sales_id, l.item_code, l.line_total
FROM src_barat.sales_header h
JOIN src_barat.sales_line l ON l.sales_id = h.sales_id
WHERE h.sales_id = 10241
  AND l.item_code = 'ITM-003653';
```

**Hasil:** `line_total = 182073.96` (sama).

#### Ringkasan Lineage

| Lapis | Objek | Nilai |
|---|---|---|
| 1 | `dbt_mart.fct_penjualan` | 182073.96 |
| 2 | `dbt_staging.stg_penjualan` | 182073.96 |
| 3 | `staging.penjualan_gabungan` | 182073.96 |
| 4 | `src_barat.sales_line` | 182073.96 |

### 3. Transformasi yang Terjadi (Dipisah per Tahap)

#### Pipeline Python Modul 7 (sebelum staging)

- Konversi satuan berat dari kilogram ke gram (khusus kolom berat, tidak berlaku untuk subtotal).
- Standarisasi kode status: `CANCELLED` (barat) diubah menjadi `BATAL`.
- Standarisasi kode kategori.
- Pemberian awalan kunci: `item_code` `'ITM-003653'` menjadi `produk_id` `'1003653'` (awalan 1.000.000 + 3653).
- Tidak ada konversi satuan atau agregasi pada subtotal.

#### `dbt_staging.stg_penjualan`

- Penyaringan transaksi dengan status selain `BATAL`.
- Penyeragaman nama kolom (misal `sumber` menjadi `sistem_asal`).
- Konversi timestamp menjadi `tanggal_transaksi` (DATE).
- Tidak ada agregasi.

#### `dbt_mart.fct_penjualan`

- Saringan karantina: `kuantitas > 0`, `harga_satuan > 0`, `diskon >= 0`, `diskon <= kuantitas * harga_satuan`.
- Lookup dimensi: `LEFT JOIN` ke `dim_produk` dan `dim_toko` untuk mengganti `produk_id` (1003653) menjadi `produk_key` (183655). Jika tidak ditemukan, nilainya `-1`.
- Tidak ada agregasi (`SUM`) pada level fakta.

### 4. Batch Pemuatan (Audit Dimension)

| Atribut | Nilai |
|---|---|
| Batch ID | 2 |
| Sumber | barat |
| Waktu muat | 2026-11-09 10:52:54.838744 |
| Status mutu | ada selisih |

---

## Analisis

### Jawaban Pertanyaan Analisis 1

Jika rekan saya mengganti ref dengan nama tabel langsung, ia memperoleh kemudahan untuk menjalankan model secara mandiri tanpa harus membangun seluruh proyek (karena dbt tidak lagi menganggapnya sebagai bagian dari DAG). Namun, ia kehilangan integritas lineage. Graf ketergantungan akan terputus, dan dbt tidak akan tahu bahwa model tersebut bergantung pada model lain. Pendirian saya: praktik ini sangat berbahaya (silent failure). Jika ada perubahan pada tabel hulu, model tersebut tidak akan ikut dibangun ulang secara otomatis, sehingga data bisa menjadi usang tanpa memunculkan error. Penggunaan ref() wajib hukumnya demi orkestrasi yang aman.

### Jawaban Pertanyaan Analisis 2

Data tetap sehat meskipun uji relationships lulus namun banyak baris menunjuk ke unknown (-1). Kedua hal ini tidak bertentangan karena uji relationships hanya memeriksa apakah nilai kunci (misalnya produk_key) ada di tabel dimensi. Baris unknown (-1) memang sengaja dibuat dan ada di tabel dimensi, sehingga uji tersebut lulus. Namun, banyaknya baris unknown mengindikasikan adanya masalah kualitas data di hulu (misalnya produk tidak terdaftar). Uji tambahan yang perlu ditulis adalah uji ambang batas (threshold test) untuk memastikan persentase baris unknown tidak melebihi batas wajar (misalnya < 1%), atau uji not_null pada ID natural di staging sebelum dipetakan ke dimensi.

### Jawaban Pertanyaan Analisis 3

Pengetahuan yang tidak akan pernah muncul di dokumentasi dbt adalah konteks bisnis dan alasan di balik aturan transformasi. Misalnya, dbt docs bisa menampilkan bahwa kolom status memiliki nilai 'BATAL', tetapi dokumentasi tidak akan pernah tahu mengapa transaksi BATAL harus disaring dari fakta (apakah karena aturan akuntansi, kebijakan retur, atau alasan lainnya). Pengetahuan semacam ini (metarule bisnis) seharusnya disimpan di dalam Data Dictionary atau Business Glossary yang dikelola oleh Data Governance, atau ditulis sebagai komentar penjelasan yang sangat detail di dalam file schema.yml pada bagian description.

---

## Kesimpulan

Angka subtotal 182073.96 terbukti konsisten dari sistem sumber (src_barat) hingga ke mart (dbt_mart.fct_penjualan) tanpa mengalami perubahan nilai, hanya mengalami transformasi struktural (standarisasi kode, penyaringan, dan lookup dimensi). Audit dimension berhasil melacak bahwa angka ini dimuat pada Batch 2 dari sumber barat. Analisis terhadap tiga pertanyaan menegaskan pentingnya penggunaan ref() untuk menjaga integritas lineage, pemahaman bahwa uji relationships tidak menjamin kualitas data secara keseluruhan, serta perlunya menyimpan konteks bisnis di luar dokumentasi teknis dbt.
