# Laporan Praktikum Modul 01 - Latihan 1.1

## Identitas

- Nama: [Naufal Aziz Ferdian]
- NIM: [124450116]
- Kelas: [RC]
- Tanggal: [01 Oktober 2026]

## Tujuan

Menyelidiki hierarki kategori produk pada tabel `kategori` (kedalaman maksimum, induk yang tidak ada, dan lingkaran acuan), lalu menentukan konsekuensinya bagi rancangan `dim_produk`.

## Lingkungan Praktikum

- Rilis dataset: NusaMart ukuran kecil, seed 42
- Server `source` (port 5433), basis data `nusamart_oltp`, schema `nusamart`
- PostgreSQL 17 lewat DSWorkbench; peran `praktikum` hanya-baca pada server sumber

## Langkah dan Hasil

**Langkah 1 - Menelusuri hierarki dengan WITH RECURSIVE**

```sql
-- @source
WITH RECURSIVE hierarki_kategori AS (
  SELECT kategori_id, nama_kategori, induk_kategori_id, 1 AS kedalaman, ARRAY[kategori_id] AS path
  FROM nusamart.kategori
  WHERE induk_kategori_id IS NULL
  UNION ALL
  SELECT k.kategori_id, k.nama_kategori, k.induk_kategori_id, h.kedalaman + 1, h.path || k.kategori_id
  FROM nusamart.kategori k
  JOIN hierarki_kategori h ON k.induk_kategori_id = h.kategori_id
  WHERE NOT k.kategori_id = ANY(h.path)
)
SELECT * FROM hierarki_kategori ORDER BY kedalaman DESC;
```

Hasil: 15 baris, terdiri dari 10 subkategori (kedalaman 2) dan 5 kategori utama (kedalaman 1). Tabel `kategori` berisi 16 baris (B.2), jadi 1 kategori tidak terjangkau dari akar.

**Langkah 2 - Melacak kategori yang induknya tidak ada**

```sql
-- @source
SELECT k.kategori_id, k.nama_kategori, k.induk_kategori_id
FROM   nusamart.kategori k
LEFT JOIN nusamart.kategori p ON p.kategori_id = k.induk_kategori_id
WHERE  k.induk_kategori_id IS NOT NULL
  AND  p.kategori_id IS NULL;
```

Hasil: 1 baris, yaitu `kategori_id` 99, `nama_kategori` "Kategori Yatim", `induk_kategori_id` 8888. Induk 8888 tidak terdaftar di tabel `kategori`.

**Jawaban tiga pertanyaan**

1. Kedalaman maksimum: 2 level.
2. Induk yang tidak ada: ada, kategori 99 menunjuk induk 8888 yang tidak terdaftar.
3. Lingkaran acuan: tidak ada.

## Analisis

- **Mengapa tidak ada lingkaran:** 15 kategori terjangkau ditambah 1 yatim sama dengan 16 baris, jadi seluruh tabel sudah terjelaskan. Bila ada lingkaran, akan tersisa kategori lain yang tidak terjangkau dari akar. Klausa `NOT k.kategori_id = ANY(h.path)` hanya mencegah perulangan tak berujung, tidak menampilkan lingkaran, sehingga pembuktiannya lewat hitungan baris.
- **Pelajaran dari profiling:** hasil query rekursif harus dicocokkan dengan `COUNT(*)` tabel. Tanpa pencocokan itu, kategori yatim tidak akan terlihat.
- **Konsekuensi bagi `dim_produk`:** hierarki yang terjangkau seragam dua level, sehingga kategori diratakan menjadi dua kolom (`kategori_utama`, `subkategori`) tanpa snowflake dan tanpa bridge table. Bila kedalaman tidak seragam, pilihannya: (a) ratakan ke N kolom tetap dan isi level kosong dengan nama induknya agar tidak ada NULL, (b) simpan kolom jalur seperti `Elektronik > Elektronik Kecil`, atau (c) pakai bridge table bila kedalaman tidak terbatas.
- **Kategori yatim:** tidak dapat diratakan dengan benar karena induknya tidak ada, sehingga dipetakan ke nilai "Tidak diketahui" pada `dim_produk`.

## Kesimpulan

Hierarki kategori NusaMart berkedalaman 2 level tanpa lingkaran acuan, tetapi memuat 1 kategori yatim (kategori 99, induk 8888). Karena hierarkinya dangkal dan seragam, kategori cukup diratakan menjadi dua kolom di `dim_produk`, dengan kategori yatim dipetakan ke "Tidak diketahui".

## Lampiran

- Query lengkap tercantum pada bagian Langkah dan Hasil.
