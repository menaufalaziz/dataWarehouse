# Laporan Praktikum Modul 07

## Identitas

- Nama: Naufal Aziz Ferdian
- NIM: 124450116
- Kelas: Pergudangan Data
- Tanggal: 14 November 2026

## Tujuan

Mendokumentasikan seluruh konflik skema dan data yang ditemukan antara tiga
sumber operasional NusaMart (`nusamart_oltp`, `nusamart_barat`,
`nusamart_timur`), menyertakan bukti angka dari hasil profiling, dan
menetapkan aturan penyelesaian yang akan diterapkan pada pipeline ETL.

## Lingkungan Praktikum

- PostgreSQL 17 pada dua server: source (port 5433) dan data warehouse (port 5434)
- Tiga basis data sumber: `nusamart_oltp`, `nusamart_barat`, `nusamart_timur`
- Basis data gudang: `nusamart_dw` dengan ekstensi `postgres_fdw`
- Skema asing: `src_barat` dan `src_timur` pada gudang, hasil `IMPORT FOREIGN SCHEMA`

## Langkah dan Hasil

### Pemetaan Kolom Antarsumber

Tabel berikut memetakan konsep bisnis yang sama ke kolom masing-masing sumber.

| Konsep bisnis | nusamart_oltp | nusamart_barat | nusamart_timur |
|---|---|---|---|
| Produk | `produk.produk_id` (integer) | `item.item_code` (teks, format `ITM-XXXXXX`) | `produk.produk_id` (integer) |
| Nama produk | `produk.nama_produk` | `item.item_name` | `produk.nama` |
| Berat | `produk.berat_gram` | `item.weight_kg` | `produk.berat_gram` |
| Kode kategori | `kategori.kode_kategori` | `item_category.category_code` | `kategori.kode` |
| Harga | `produk.harga_jual` | `item.unit_price` | `produk.harga` |
| Pelanggan | `pelanggan.pelanggan_id`, `nama`, `kota` | `customer.cust_id`, `cust_name`, `city` | `pelanggan.pelanggan_id`, `nama`, `kota` |
| Kepala struk | `transaksi.transaksi_id`, `nomor_struk`, `toko_id`, `waktu_transaksi`, `metode_bayar`, `status` | `sales_header.sales_id`, `receipt_no`, `store_id`, `sales_ts`, `payment`, `sales_status` | `transaksi.transaksi_id`, `no_struk`, `toko_id`, `waktu`, `bayar`, `status`, ditambah `dicatat_pada` |
| Baris struk | `transaksi_item.kuantitas`, `harga_satuan`, `diskon`, `subtotal` | `sales_line.qty`, `unit_price`, `disc_amount`, `line_total` | `transaksi_baris.jumlah`, `harga`, `potongan`, `total_baris` |

### Konflik yang Ditemukan

#### Konflik 1 — Satuan Berat

**Bukti angka:**

Query:

```sql
-- @dw
SELECT 'oltp (gram)' AS sumber, MIN(berat_gram) AS minimum,
       ROUND(AVG(berat_gram), 2) AS rata_rata, MAX(berat_gram) AS maksimum
FROM   src_oltp.produk
UNION ALL
SELECT 'barat (?)', MIN(weight_kg), ROUND(AVG(weight_kg), 2), MAX(weight_kg)
FROM   src_barat.item
UNION ALL
SELECT 'timur (gram)', MIN(berat_gram), ROUND(AVG(berat_gram), 2), MAX(berat_gram)
FROM   src_timur.produk;
```

Keluaran:

```
    sumber    | minimum | rata_rata | maksimum
--------------+---------+-----------+----------
 oltp (gram)  |    5.05 |   2500.26 |  4999.97
 barat (?)    |  0.0056 |      2.53 |   4.9996
 timur (gram) |    6.81 |   2515.06 |  4999.92
(3 baris)
```

Rata-rata berat sumber barat (2,53) berselisih sekitar seribu kali dari sumber
utama (2.500,26) dan timur (2.515,06). Nama kolom `weight_kg` pada sumber barat
mengonfirmasi satuannya adalah kilogram.

**Aturan penyelesaian:** Konstanta `KONVERSI_BERAT` pada `transform.py`
mengalikan nilai berat sumber barat dengan 1.000 pada tahap transform sebelum
dimuat ke gudang.

---

#### Konflik 2 — Kode dan Nama Kategori

**Bukti angka:**

Query:

```sql
-- @dw
SELECT 'oltp' AS sumber, kode_kategori AS kode, nama_kategori AS nama
FROM   src_oltp.kategori WHERE induk_kategori_id IS NULL
UNION ALL
SELECT 'barat', category_code, category_name FROM src_barat.item_category
UNION ALL
SELECT 'timur', kode, nama FROM src_timur.kategori
ORDER  BY 1, 2;
```

Keluaran:

```
 sumber | kode |      nama
--------+------+----------------
 barat  | BEV  | Beverages
 barat  | ELC  | Electronics
 barat  | HHD  | Household
 barat  | PCR  | Personal Care
 barat  | SNK  | Snacks
 oltp   | ELK  | Elektronik
 oltp   | MKN  | Makanan
 oltp   | MNM  | Minuman
 oltp   | PRW  | Perawatan Diri
 oltp   | RTG  | Rumah Tangga
 timur  | DRK  | Minuman
 timur  | FOD  | Makanan
 timur  | HSE  | Rumah Tangga
(13 baris)
```

Tiga sumber memakai kode dan bahasa yang berbeda untuk kategori yang sama.
`BEV`, `DRK`, dan `MNM` sama-sama berarti Minuman. Sumber barat memakai bahasa
Inggris dan memiliki lima kategori; sumber timur memakai bahasa Indonesia dengan
kode berbeda dan hanya memiliki tiga kategori.

**Aturan penyelesaian:** Dict `PETA_KATEGORI` pada `transform.py` memetakan
kode sumber barat dan timur ke kode baku sumber utama:

| Sumber | Kode Asal | Kode Baku |
|---|---|---|
| barat | BEV | MNM |
| barat | SNK | MKN |
| barat | HHD | RTG |
| barat | PCR | PRW |
| barat | ELC | ELK |
| timur | DRK | MNM |
| timur | FOD | MKN |
| timur | HSE | RTG |

---

#### Konflik 3 — Kode Status Transaksi

**Bukti angka:**

Query:

```sql
-- @dw
SELECT 'oltp' AS sumber, status, COUNT(*) AS transaksi
FROM   src_oltp.transaksi GROUP BY 1, 2
UNION ALL
SELECT 'barat', sales_status, COUNT(*) FROM src_barat.sales_header GROUP BY 1, 2
UNION ALL
SELECT 'timur', status, COUNT(*) FROM src_timur.transaksi GROUP BY 1, 2
ORDER  BY 1, 2;
```

Keluaran:

```
 sumber |   status  | transaksi
--------+-----------+-----------
 barat  | CANCELLED |      3881
 barat  | DONE      |    196341
 oltp   | BATAL     |     35048
 oltp   | PENDING   |      8827
 oltp   | SELESAI   |   1705625
 timur  | BATAL     |      3259
 timur  | SELESAI   |    164324
(7 baris)
```

Sumber barat memakai kode berbahasa Inggris (`DONE`, `CANCELLED`). Sumber utama
memiliki status `PENDING` (8.827 transaksi) yang tidak dikenal sumber lain.

**Aturan penyelesaian:** Dict `PETA_STATUS` pada `transform.py` memetakan status
barat ke kode baku. Status `PENDING` tetap dimuat ke fakta agar angka Modul 2–6
tidak bergeser — hanya `BATAL` yang dikecualikan dari pemuatan fakta.

---

#### Konflik 4 — Natural Key Bertumpuk Antarsumber

**Bukti angka:**

Dari hasil query B.1 (struktur kolom):

```
 src_barat | item    | item_code varchar   -- teks "ITM-000123"
 src_timur | produk  | produk_id int4      -- integer mulai dari 1
 src_oltp  | produk  | produk_id int4      -- integer mulai dari 1
```

`produk_id = 7` pada sumber timur dan `produk_id = 7` pada sumber utama adalah
produk yang berbeda. Rentang integer ketiganya bertumpuk karena masing-masing
sistem penomorannya dimulai dari 1.

**Aturan penyelesaian:** Dict `AWALAN_KUNCI` pada `transform.py` memberikan
rentang kunci terpisah di gudang. Sumber utama tetap memakai kuncinya sendiri
agar baris Modul 2–6 tidak berubah.

| Sumber | Awalan | Contoh kunci gudang |
|---|---|---|
| oltp | 0 | produk_id 7 → 7 |
| barat | 1000000 | ITM-000123 → 1000123 |
| timur | 2000000 | produk_id 7 → 2000007 |

---

#### Konflik 5 — Identitas Pelanggan Lintas Sumber

**Bukti angka:**

Query jumlah nama yang muncul di lebih dari satu sumber:

```sql
-- @dw
SELECT COUNT(*) FILTER (WHERE sumber = 2) AS di_dua_sumber,
       COUNT(*) FILTER (WHERE sumber = 3) AS di_tiga_sumber
FROM ( SELECT lower(regexp_replace(nama, '[^a-zA-Z ]', '', 'g')) AS n,
              COUNT(DISTINCT s) AS sumber
       FROM ( SELECT nama, 'oltp' AS s FROM src_oltp.pelanggan
              UNION ALL SELECT cust_name, 'barat' FROM src_barat.customer
              UNION ALL SELECT nama, 'timur' FROM src_timur.pelanggan ) g
       GROUP BY 1 ) x;
```

Keluaran:

```
 di_dua_sumber | di_tiga_sumber
---------------+----------------
          1013 |            607
(1 baris)
```

Sebanyak 1.620 nama muncul di dua sumber atau lebih. Tanpa object
identification, setiap orang yang terdaftar di beberapa sistem terhitung
sebagai dua atau tiga pelanggan berbeda.

**Aturan penyelesaian:** Fungsi `identifikasi_pelanggan` pada `transform.py`
menjalankan tiga langkah:

1. **Blocking** menurut kota dan kata pertama nama yang dinormalkan, untuk
   membatasi jumlah perbandingan.
2. **Penilaian** menggunakan `SequenceMatcher` dengan ambang 0,88. Di atas
   ambang: satu orang. Di bawah ambang − 0,08: dua orang. Di antaranya:
   dikirim ke `tinjau-manual.csv` untuk ditinjau manusia.
3. **Survivorship** memakai urutan kepercayaan oltp → barat → timur. Nilai
   diambil dari sumber paling tepercaya yang nilainya tidak kosong.

Keterbatasan yang disengaja: pelanggan yang sama dengan kota berbeda atau kata
pertama nama yang berbeda tidak akan pernah dibandingkan.

---

#### Konflik 6 — Transaksi Sumber Timur Datang Terlambat

**Bukti angka:**

Dari hasil query D.4 sesudah pipeline berjalan:

```sql
-- @dw
SELECT dt.tanggal, COUNT(*) AS baris_fakta
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_tanggal dt ON dt.tanggal_key = f.tanggal_key
WHERE  f.sumber_asal = 'timur'
GROUP  BY dt.tanggal
ORDER  BY dt.tanggal;
```

Keluaran:

```
  tanggal   | baris_fakta
------------+-------------
 2024-06-05 |           3
 2024-06-11 |         142
 2024-06-12 |         407
(3 baris)
```

Semua 552 baris timur pada batch `2024-06-15` terjadi pada tanggal yang lebih
awal (paling banyak pada 2024-06-12, selisih tiga hari). Kolom `dicatat_pada`
hanya ada pada `src_timur.transaksi`, tidak pada dua sumber lain.

**Aturan penyelesaian:** Query ekstraksi sumber timur pada `pipeline.py`
memfilter menurut `dicatat_pada` (saat data sampai ke gudang), bukan `waktu`
(saat transaksi terjadi). Pencarian kunci dimensi pada `SQL_MUAT_FAKTA`
menggunakan rentang tanggal `waktu_transaksi`, sehingga transaksi yang datang
terlambat tetap menunjuk versi dimensi yang berlaku saat transaksi terjadi,
bukan versi kini.

---

## Analisis

Keenam konflik yang ditemukan terbagi dalam tiga kategori berbeda yang
memerlukan pendekatan penyelesaian yang berbeda pula.

**Konflik nilai (1–3):** Satuan berat, kode kategori, dan kode status adalah
konflik yang dapat diselesaikan dengan aturan yang ditulis sekali sebagai dict
pada `transform.py`. Aturan yang berupa data dapat dicetak, diperiksa, dan
diuji tanpa menjalankan pipeline, berbeda dengan aturan yang tersembunyi di
dalam percabangan `if`.

**Konflik identitas (4–5):** Natural key yang bertumpuk dan pelanggan lintas
sumber adalah konflik yang memerlukan keputusan, bukan sekadar pemetaan.
Konflik 4 diselesaikan dengan awalan deterministik yang tidak memerlukan
perbandingan antarbaris. Konflik 5 memerlukan algoritma kemiripan dengan ambang
yang dipilih secara konservatif — lebih baik membiarkan satu orang tercatat
dua kali daripada menggabungkan dua orang berbeda, karena kesalahan penggabungan
nyaris mustahil ditemukan kembali.

**Konflik waktu (6):** Keterlambatan tiga hari pada sumber timur adalah
konsekuensi arsitektur sistem sumber yang tidak dapat diubah. Penanganannya
bukan memperbaiki sumber, melainkan memastikan pipeline mengambil data menurut
waktu kedatangan dan menempatkannya pada waktu kejadian yang benar di gudang.

## Kesimpulan

Ditemukan enam konflik antara tiga sumber operasional NusaMart. Konflik 1–3
diselesaikan dengan aturan pemetaan statis pada `transform.py`. Konflik 4
diselesaikan dengan pemberian awalan kunci per sumber. Konflik 5 diselesaikan
dengan object identification berbasis kemiripan nama dengan ambang 0,88 dan
ditambah laporan zona ragu untuk ditinjau manusia. Konflik 6 diselesaikan
dengan pemisahan waktu kedatangan dan waktu kejadian pada tahap ekstraksi dan
pencarian dimensi. Seluruh aturan penyelesaian ditulis sebagai data yang dapat
diaudit, bukan sebagai logika tersembunyi di dalam pipeline.

## Lampiran

### Lampiran A — Struktur Lengkap Tabel Asing

```sql
-- @dw
SELECT table_schema AS sumber, table_name AS tabel,
       string_agg(column_name || ' ' || udt_name, ', '
                  ORDER BY ordinal_position) AS kolom
FROM   information_schema.columns
WHERE  table_schema IN ('src_barat', 'src_timur')
GROUP  BY table_schema, table_name
ORDER  BY table_schema, table_name;
```

Keluaran:

```
   sumber  |      tabel      | kolom
-----------+-----------------+-------
 src_barat | customer        | cust_id int4, cust_name varchar, city varchar, join_date date
 src_barat | item            | item_code varchar, item_name varchar, category_id int4, brand varchar, unit varchar, weight_kg numeric, unit_price numeric, is_active bool
 src_barat | item_category   | category_id int4, category_code varchar, category_name varchar
 src_barat | sales_header    | sales_id int8, receipt_no varchar, store_id int4, cust_id int4, sales_ts timestamp, payment varchar, total_amount numeric, sales_status varchar
 src_barat | sales_line      | line_id int8, sales_id int8, item_code varchar, qty numeric, unit_price numeric, disc_amount numeric, line_total numeric
 src_timur | kategori        | kategori_id int4, kode varchar, nama varchar
 src_timur | pelanggan       | pelanggan_id int4, nama varchar, kota varchar, terdaftar date
 src_timur | produk          | produk_id int4, nama varchar, kategori_id int4, berat_gram numeric, harga numeric
 src_timur | transaksi       | transaksi_id int8, no_struk varchar, toko_id int4, pelanggan_id int4, waktu timestamp, dicatat_pada timestamp, bayar varchar, total numeric, status varchar
 src_timur | transaksi_baris | baris_id int8, transaksi_id int8, produk_id int4, jumlah numeric, harga numeric, potongan numeric, total_baris numeric
(10 baris)
```

### Lampiran B — Contoh Nama yang Muncul di Lebih dari Satu Sumber

```sql
-- @dw
SELECT lower(regexp_replace(nama, '[^a-zA-Z ]', '', 'g')) AS nama_normal,
       COUNT(*) AS jumlah_catatan,
       string_agg(DISTINCT sumber, ', ') AS muncul_di
FROM ( SELECT nama, 'oltp'  AS sumber FROM src_oltp.pelanggan
       UNION ALL SELECT cust_name, 'barat' FROM src_barat.customer
       UNION ALL SELECT nama, 'timur' FROM src_timur.pelanggan ) g
GROUP  BY 1
HAVING COUNT(*) > 1
ORDER  BY jumlah_catatan DESC, nama_normal
LIMIT  10;
```

Keluaran (10 baris pertama):

```
     nama_normal     | jumlah_catatan |     muncul_di
---------------------+----------------+--------------------
 ana mustofa         |              6 | barat, oltp, timur
 jasmin puspasari    |              6 | barat, oltp, timur
 latika sihombing    |              6 | barat, oltp
 putri permata       |              6 | oltp, timur
 rika narpati        |              6 | barat, oltp, timur
 sabrina hardiansyah |              6 | barat, oltp, timur
 titi padmasari      |              6 | barat, oltp, timur
 yance sihotang      |              6 | barat, oltp, timur
 agnes gunarto       |              5 | oltp
 bella maryati       |              5 | barat, oltp
(10 baris)
```
