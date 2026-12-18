# Laporan Praktikum Modul 01 - Latihan 1.2

## Identitas

- Nama: [Naufal Aziz Ferdian]
- NIM: [124450116]
- Kelas: [RC]
- Tanggal: [01 Oktober 2026]

## Tujuan

Memilih satu temuan anomali dari Bagian C.4, menentukan perlakuannya (diperbaiki, dibuang, atau dipertahankan dengan penanda) beserta alasannya, dan menyebutkan pihak di NusaMart yang berwenang memutuskan.

## Lingkungan Praktikum

- Rilis dataset: NusaMart ukuran kecil, seed 42
- Server `source` (port 5433), basis data `nusamart_oltp`, schema `nusamart`
- PostgreSQL 17 lewat DSWorkbench; peran `praktikum` hanya-baca pada server sumber

## Langkah dan Hasil

**Temuan yang dipilih (C.4):** baris `transaksi_item` dengan `kuantitas` tidak positif.

```sql
-- @source
SELECT COUNT(*) FILTER (WHERE kuantitas <= 0) AS kuantitas_tidak_positif
FROM   nusamart.transaksi_item;

SELECT transaksi_item_id, transaksi_id, produk_id,
       kuantitas, harga_satuan, diskon, subtotal
FROM   nusamart.transaksi_item
WHERE  kuantitas <= 0
ORDER  BY transaksi_item_id
LIMIT  5;
```

Hasil: 36 baris dengan `kuantitas` ≤ 0. Contoh: `transaksi_item_id` 2934 (transaksi 980, produk 16045), kuantitas -6, harga satuan 109.038,84, subtotal -654.233,04.

**Keputusan:** dipertahankan apa adanya dengan penanda (flag), misalnya kolom `is_koreksi` pada tabel fakta.

**Pihak yang berwenang:** Manajer Operasional Toko (asal pencatatan koreksi) bersama Manajer Keuangan (dampak ke angka pendapatan). Tim gudang data hanya menyiapkan mekanisme penanda dan melaksanakan keputusan itu.

## Analisis

Dugaan penyebab: koreksi transaksi dicatat sebagai baris bernilai negatif. Tiga pilihan perlakuan dibandingkan:

- **Dibuang:** penjualan bersih menjadi lebih besar dari kenyataan dan jejak audit hilang.
- **Diperbaiki** (dibalik menjadi positif): mengubah makna transaksi berdasarkan tebakan. Data sumber juga read-only, dan perbaikan kualitas hanya boleh dilakukan di staging atau gudang.
- **Dipertahankan dengan penanda:** total tetap benar, jejak audit utuh, dan analis dapat memilih menyertakan atau mengecualikan koreksi sesuai kebutuhan laporan.

Keputusan ini menyangkut angka pendapatan dan proses di toko, sehingga wewenangnya ada pada pihak bisnis, bukan tim gudang data.

## Kesimpulan

Dari 36 baris berkuantitas tidak positif, perlakuan yang paling aman adalah mempertahankannya dengan penanda, karena kemungkinan besar merupakan koreksi sah. Keputusan akhir berada pada Manajer Operasional Toko dan Manajer Keuangan NusaMart.

## Lampiran

- Query lengkap tercantum pada bagian Langkah dan Hasil.
