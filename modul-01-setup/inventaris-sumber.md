# Inventaris Sumber — NusaMart (nusamart_oltp)

**Modul 01 — Menyiapkan Lingkungan dan Membaca Sumber Data**

## 0. Konteks dan Asumsi

- Rilis dataset: NusaMart ukuran kecil, versi 2026.1, seed 42 (500.547 baris total pada 12 tabel).
- Basis data: `nusamart_oltp`, schema `nusamart`, server source (localhost:5433), PostgreSQL 17.11, peran `praktikum` (hanya-baca).
- Semua jumlah baris berasal dari `COUNT(*)`, bukan dari perkiraan katalog.
- Bukti lingkungan: lihat `bukti-lingkungan.txt`. Di Windows `pg_isready` tidak tersedia pada paket Workbench, sehingga keterjangkauan server dibuktikan dengan `psql` (yang menjalankan query sungguhan).
- **Asumsi:** kolom "Dugaan penyebab" adalah dugaan berdasarkan pola data, belum dikonfirmasi pemilik sistem NusaMart.

## 1. Tabel Inventarisasi

| Tabel | Jumlah baris | Kunci | Catatan |
|---|---:|---|---|
| produk | 180.000 | PK produk_id; UNIQUE sku | kategori_id tanpa foreign key |
| persediaan_harian | 120.000 | PK (tanggal, toko_id, produk_id); FK toko_id | produk_id tanpa foreign key |
| transaksi_item | 100.000 | PK transaksi_item_id; FK transaksi_id | produk_id tanpa foreign key; tanpa CHECK apa pun |
| pelanggan | 60.000 | PK pelanggan_id | kode_member tidak dideklarasikan unik |
| transaksi | 34.986 | PK transaksi_id; FK toko_id, pelanggan_id, pegawai_id | nomor_struk tidak dideklarasikan unik dan terbukti tidak unik global (lihat temuan 1) |
| promosi_produk | 3.871 | PK (promosi_id, produk_id); FK promosi_id | produk_id tanpa foreign key |
| pegawai | 1.200 | PK pegawai_id; FK toko_id | — |
| toko | 240 | PK toko_id; UNIQUE kode_toko | — |
| retur_item | 141 | PK (retur_id, produk_id); FK retur_id | produk_id tanpa foreign key |
| retur | 69 | PK retur_id; FK transaksi_id | — |
| promosi | 24 | PK promosi_id; UNIQUE kode_promo | — |
| kategori | 16 | PK kategori_id | induk_kategori_id mengacu diri sendiri tanpa foreign key |

Perkiraan katalog (`reltuples`) sama persis dengan `COUNT(*)` karena Workbench menjalankan `ANALYZE` di akhir pemuatan. Itu kebetulan keadaan, bukan jaminan, sehingga laporan memakai `COUNT(*)`. Rata-rata ada 2,86 baris per struk (100.000 ÷ 34.986).

## 2. Enam Relasi Tanpa Foreign Key

Relasi ini tidak tergambar pada `erd-sumber.png` karena diagram hanya menggambar foreign key yang terpasang. Keenamnya diuji integritasnya pada bagian 4.

| No. | Kolom anak | Induk yang dimaksud |
|---|---|---|
| 1 | kategori.induk_kategori_id | kategori.kategori_id (acuan diri sendiri) |
| 2 | persediaan_harian.produk_id | produk.produk_id |
| 3 | produk.kategori_id | kategori.kategori_id |
| 4 | promosi_produk.produk_id | produk.produk_id |
| 5 | retur_item.produk_id | produk.produk_id |
| 6 | transaksi_item.produk_id | produk.produk_id |

## 3. Temuan Kualitas Data

| No. | Temuan | Jumlah baris | Dugaan penyebab |
|---|---|---|---|
| 1 | nomor_struk tidak unik secara global; unik per (toko_id, nomor_struk) | 34.986 struk, 179 nomor berbeda; ST00000001 dipakai 240 toko; kombinasi ganda (toko_id, nomor_struk) = 0 | Pencacah struk berjalan per toko |
| 2 | pelanggan_id kosong | 14.059 dari 34.986 (40,18%) | Pembeli tidak menunjukkan kartu anggota; fakta bisnis yang sah, bukan kerusakan |
| 3 | Transaksi berstatus BATAL dan PENDING tetap tersimpan | 730 (2,09%) dan 170 (0,49%) | Sistem kasir menyimpan jejak pembatalan untuk audit, bukan menghapus baris |
| 4 | Produk tanpa kategori | 363 dari 180.000 | Produk baru yang belum dikategorikan tim merchandising |
| 5 | subtotal tidak sama dengan kuantitas × harga_satuan − diskon | 64; selisih Rp940,97 sampai Rp350.898,11; total Rp4.301.714,89 | Pembulatan atau diskon bertingkat yang dihitung aplikasi tanpa memutakhirkan komponennya; seluruh selisih positif, jadi sebabnya sistematis |
| 6 | kuantitas tidak positif | 36 | Koreksi transaksi dicatat sebagai baris bernilai negatif |
| 7 | harga_satuan tidak positif | 51 | Barang hadiah atau sampel dicatat berharga nol |
| 8 | diskon negatif | 52 | Diskon negatif menaikkan subtotal; kemungkinan salah tanda saat koreksi manual |
| 9 | subtotal negatif | 59 | Akibat lanjutan temuan 6 dan 7 |
| 10 | tanggal_lahir pelanggan kosong, di masa depan, atau sebelum 1920 | 2.736; 72; 59 | Pendaftaran anggota tanpa validasi rentang |
| 11 | berat_gram produk kosong | 5.510 | Berat tidak wajib diisi untuk produk non-timbang |

Contoh baris bermasalah (bukti, dari `transaksi_item`):

| transaksi_item_id | transaksi_id | produk_id | kuantitas | harga_satuan | diskon | subtotal |
|---:|---:|---:|---:|---:|---:|---:|
| 565 | 185 | 116216 | 6.000 | 78112.40 | -500.00 | 469174.40 |
| 582 | 189 | 71037 | 2.000 | 87945.33 | -500.00 | 176390.66 |
| 1816 | 594 | 79000 | 1.000 | 239239.68 | -500.00 | 239739.68 |
| 1978 | 644 | 113492 | 1.000 | 268786.64 | -500.00 | 269286.64 |
| 2934 | 980 | 16045 | -6.000 | 109038.84 | 0.00 | -654233.04 |

## 4. Hasil Nol dan Profil Lain (juga menjadi bukti)

- Tidak ada baris yatim pada keenam relasi tanpa foreign key, dan tidak ada struk tanpa baris item. Modul 2 boleh memakai INNER JOIN, tetapi pemeriksaan ini harus diulang setiap kali sumber bertambah.
- Tidak ada struk yang total_bayar-nya berbeda dari jumlah subtotal barisnya (0 dari 34.986). Selisih rekonsiliasi Modul 2, bila ada, tidak berasal dari sini.
- Tidak ada hari tanpa transaksi: 730 hari bertransaksi dari 730 hari kalender (2024-01-01 sampai 2025-12-30).
- Saldo persediaan konsisten: 0 saldo tidak cocok, 0 saldo negatif.
- Pasangan (transaksi_id, produk_id) unik pada dataset ini (0 duplikat), tetapi **tidak dijamin constraint**. Kunci baris struk tetap transaksi_item_id.
- sku unik: 180.000 dari 180.000 (dijamin constraint UNIQUE).
- Kardinalitas rendah (kandidat atribut dimensi): 7 provinsi, 23 kota, 4 tipe toko, 5 metode bayar.
- Produk nonaktif: 10.978.
- Kolom yang berpotensi berubah dan perlu dicatat untuk Modul 3 (SCD): produk.kategori_id, produk.harga_jual, pelanggan.segmen, pelanggan.kota. *(Asumsi: dicatat berdasarkan nama kolom, belum diuji.)*

## 5. Query yang Dipakai

Semua query dijalankan di editor SQL Workbench, server **source**, basis data `nusamart_oltp`.

### 5.1 Volume dan struktur (B.2, C.1)

```sql
-- Jumlah baris sebenarnya
SELECT table_name,
       (xpath('/row/c/text()',
              query_to_xml(format('SELECT COUNT(*) AS c FROM nusamart.%I',
                                  table_name),
                           false, true, '')))[1]::text::bigint AS jumlah_baris
FROM   information_schema.tables
WHERE  table_schema = 'nusamart'
ORDER  BY jumlah_baris DESC;

-- Perkiraan katalog dan ukuran
SELECT c.relname                                       AS tabel,
       c.reltuples::bigint                             AS perkiraan_baris,
       pg_size_pretty(pg_total_relation_size(c.oid))   AS ukuran_total
FROM   pg_class c
JOIN   pg_namespace n ON n.oid = c.relnamespace
WHERE  n.nspname = 'nusamart' AND c.relkind = 'r'
ORDER  BY pg_total_relation_size(c.oid) DESC;

-- Kunci primer, unik, dan asing yang terpasang (24 baris)
SELECT conrelid::regclass            AS tabel,
       CASE contype WHEN 'p' THEN 'PRIMARY KEY'
                    WHEN 'u' THEN 'UNIQUE'
                    ELSE 'FOREIGN KEY' END AS jenis,
       pg_get_constraintdef(oid)     AS definisi
FROM   pg_constraint
WHERE  connamespace = 'nusamart'::regnamespace
  AND  contype IN ('p', 'u', 'f')
ORDER  BY conrelid::regclass::text, contype DESC, conname;

-- Kolom *_id tanpa constraint (6 baris)
SELECT a.attrelid::regclass AS tabel, a.attname AS kolom
FROM   pg_attribute a
JOIN   pg_class c ON c.oid = a.attrelid
WHERE  c.relnamespace = 'nusamart'::regnamespace AND c.relkind = 'r'
  AND  a.attnum > 0 AND NOT a.attisdropped
  AND  a.attname LIKE '%\_id'
  AND  NOT EXISTS (SELECT 1 FROM pg_constraint k
                   WHERE k.conrelid = a.attrelid AND k.contype = 'f'
                     AND a.attnum = ANY (k.conkey))
  AND  NOT EXISTS (SELECT 1 FROM pg_constraint k
                   WHERE k.conrelid = a.attrelid AND k.contype = 'p'
                     AND k.conkey = ARRAY[a.attnum])
ORDER  BY 1, 2;
```

### 5.2 Keunikan kunci (C.2)

```sql
SELECT COUNT(*)                                AS baris,
       COUNT(DISTINCT nomor_struk)             AS struk_unik,
       COUNT(*) - COUNT(DISTINCT nomor_struk)  AS selisih
FROM   nusamart.transaksi;

SELECT COUNT(*) AS kombinasi_ganda
FROM (
  SELECT toko_id, nomor_struk
  FROM   nusamart.transaksi
  GROUP  BY toko_id, nomor_struk
  HAVING COUNT(*) > 1
) t;

SELECT nomor_struk,
       COUNT(*)                 AS dipakai,
       COUNT(DISTINCT toko_id)  AS oleh_toko
FROM   nusamart.transaksi
GROUP  BY nomor_struk
ORDER  BY dipakai DESC, nomor_struk
LIMIT  3;

SELECT COUNT(*) AS struk_dengan_produk_ganda
FROM (
  SELECT transaksi_id, produk_id
  FROM   nusamart.transaksi_item
  GROUP  BY transaksi_id, produk_id
  HAVING COUNT(*) > 1
) t;

SELECT COUNT(*) AS baris, COUNT(DISTINCT sku) AS sku_berbeda
FROM   nusamart.produk;
```

### 5.3 Kelengkapan dan rentang nilai (C.3)

```sql
SELECT COUNT(*) AS total,
       COUNT(*) FILTER (WHERE pelanggan_id IS NULL) AS tanpa_pelanggan,
       ROUND(100.0 * COUNT(*) FILTER (WHERE pelanggan_id IS NULL)
             / COUNT(*), 2) AS persen_null,
       MIN(waktu_transaksi) AS paling_awal,
       MAX(waktu_transaksi) AS paling_akhir
FROM   nusamart.transaksi;

SELECT status, COUNT(*) AS jumlah,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS persen
FROM   nusamart.transaksi
GROUP  BY status
ORDER  BY jumlah DESC;

SELECT COUNT(DISTINCT waktu_transaksi::date)             AS hari_bertransaksi,
       MAX(waktu_transaksi::date)
         - MIN(waktu_transaksi::date) + 1                AS hari_kalender
FROM   nusamart.transaksi;

SELECT COUNT(*)                                          AS total_produk,
       COUNT(*) FILTER (WHERE kategori_id IS NULL)       AS tanpa_kategori,
       COUNT(*) FILTER (WHERE berat_gram IS NULL)        AS tanpa_berat,
       COUNT(*) FILTER (WHERE NOT aktif)                 AS nonaktif
FROM   nusamart.produk;

SELECT COUNT(*)                                                   AS total_pelanggan,
       COUNT(*) FILTER (WHERE tanggal_lahir IS NULL)              AS lahir_kosong,
       COUNT(*) FILTER (WHERE tanggal_lahir > DATE '2026-01-01')  AS lahir_di_masa_depan,
       COUNT(*) FILTER (WHERE tanggal_lahir < DATE '1920-01-01')  AS lahir_sebelum_1920
FROM   nusamart.pelanggan;

SELECT COUNT(DISTINCT provinsi)   AS provinsi,
       COUNT(DISTINCT kota)       AS kota,
       COUNT(DISTINCT tipe_toko)  AS tipe_toko,
       (SELECT COUNT(DISTINCT metode_bayar) FROM nusamart.transaksi) AS metode_bayar
FROM   nusamart.toko;
```

### 5.4 Integritas relasi dan anomali (C.4)

```sql
-- Baris yatim pada relasi tanpa foreign key
SELECT 'transaksi_item -> produk' AS relasi, COUNT(*) AS baris_yatim
FROM      nusamart.transaksi_item ti
LEFT JOIN nusamart.produk p ON p.produk_id = ti.produk_id
WHERE     p.produk_id IS NULL
UNION ALL
SELECT 'produk -> kategori', COUNT(*)
FROM      nusamart.produk p
LEFT JOIN nusamart.kategori k ON k.kategori_id = p.kategori_id
WHERE     p.kategori_id IS NOT NULL AND k.kategori_id IS NULL
UNION ALL
SELECT 'promosi_produk -> produk', COUNT(*)
FROM      nusamart.promosi_produk pp
LEFT JOIN nusamart.produk p ON p.produk_id = pp.produk_id
WHERE     p.produk_id IS NULL
UNION ALL
SELECT 'persediaan_harian -> produk', COUNT(*)
FROM      nusamart.persediaan_harian ph
LEFT JOIN nusamart.produk p ON p.produk_id = ph.produk_id
WHERE     p.produk_id IS NULL
UNION ALL
SELECT 'retur_item -> produk', COUNT(*)
FROM      nusamart.retur_item ri
LEFT JOIN nusamart.produk p ON p.produk_id = ri.produk_id
WHERE     p.produk_id IS NULL
UNION ALL
SELECT 'struk tanpa baris item', COUNT(*)
FROM      nusamart.transaksi t
LEFT JOIN nusamart.transaksi_item ti ON ti.transaksi_id = t.transaksi_id
WHERE     ti.transaksi_id IS NULL
ORDER  BY relasi;

-- Konsistensi aritmetika baris struk
SELECT COUNT(*)                  AS subtotal_tidak_cocok,
       ROUND(MIN(selisih), 2)    AS selisih_min,
       ROUND(MAX(selisih), 2)    AS selisih_maks,
       ROUND(SUM(selisih), 2)    AS total_selisih
FROM (
  SELECT subtotal - (kuantitas * harga_satuan - diskon) AS selisih
  FROM   nusamart.transaksi_item
  WHERE  ROUND(kuantitas * harga_satuan - diskon, 2) <> ROUND(subtotal, 2)
) t;

-- Kepala struk terhadap baris-barisnya
SELECT COUNT(*) AS struk_total_tidak_cocok
FROM (
  SELECT t.transaksi_id
  FROM   nusamart.transaksi t
  JOIN   nusamart.transaksi_item ti ON ti.transaksi_id = t.transaksi_id
  GROUP  BY t.transaksi_id, t.total_bayar
  HAVING ROUND(t.total_bayar, 2) <> ROUND(SUM(ti.subtotal), 2)
) s;

-- Nilai tidak masuk akal
SELECT COUNT(*) FILTER (WHERE kuantitas <= 0)     AS kuantitas_tidak_positif,
       COUNT(*) FILTER (WHERE diskon < 0)         AS diskon_negatif,
       COUNT(*) FILTER (WHERE harga_satuan <= 0)  AS harga_tidak_positif,
       COUNT(*) FILTER (WHERE subtotal < 0)       AS subtotal_negatif
FROM   nusamart.transaksi_item;

-- Saldo persediaan
SELECT COUNT(*) FILTER (WHERE saldo_akhir <> saldo_awal + masuk - keluar) AS saldo_tidak_cocok,
       COUNT(*) FILTER (WHERE saldo_akhir < 0)                            AS saldo_negatif
FROM   nusamart.persediaan_harian;

-- Contoh baris bermasalah
SELECT transaksi_item_id, transaksi_id, produk_id,
       kuantitas, harga_satuan, diskon, subtotal
FROM   nusamart.transaksi_item
WHERE  kuantitas <= 0 OR harga_satuan <= 0 OR diskon < 0
ORDER  BY transaksi_item_id
LIMIT  5;
```
