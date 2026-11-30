# Catatan Optimisasi Modul 06

## Identitas
- Nama: Naufal Aziz Ferdian
- NIM: 124450116
- Kelas: RC
- Tanggal: 14 November 2026

## Lingkungan Praktikum
- DBMS: PostgreSQL 17, gudang `nusamart_dw`, skema `gudang` dan `mart`.
- Dataset: kecil (100.000 baris staging, 97.802 baris fakta). Dataset sedang (5 juta baris) tidak tersedia, sehingga pengukuran dilakukan pada ukuran ini.
- Query uji: `q-baseline.sql` (tanpa predikat kunci partisi) dan `q-pruning.sql` (dengan `f.tanggal_key BETWEEN 20240101 AND 20240630`).
- Pembanding utama: jumlah halaman (`shared hit + shared read`) pada simpul teratas. Waktu hanya pelengkap.

## Tabel Ringkasan

Query uji: nilai penjualan per kategori per bulan, Provinsi Lampung, Januari–Juni 2024.

| Tindakan | Partisi | Halaman total | Halaman scan fakta | Waktu | Ruang |
|---|---:|---:|---:|---:|---|
| B.2 tanpa pruning | 85 | 15.126 | 1.175 | 47,95 ms | 0 |
| B.3 dengan pruning | 6 | 14.187 | 304 | 29,03 ms | 0 |

Catatan: selisih total (939 halaman) lebih kecil daripada selisih scan fakta (871 halaman) karena kedua rencana didominasi `Index Scan using dim_produk_pkey` (13.870 vs 13.868 halaman) yang dijalankan 3.467 kali — sekali per baris fakta Lampung. Bagian itu tidak disentuh partisi. Baseline A.1 (tanpa partisi) terukur 1.156 halaman; B.2 lebih tinggi karena perencana beralih ke Nested Loop + Index Scan pada tabel berpartisi.

## Bukti Pruning

**B.2 — pruning gagal.** Rencana memuat 85 simpul `Seq Scan on fakta_penjualan_*`, termasuk partisi kosong 2020–2023, 2026, dan DEFAULT. Penyebab: penyaringan tanggal ada di `dim_tanggal.tanggal`, bukan `f.tanggal_key`. Perencana tidak punya dasar membuang partisi saat menyusun rencana.

- Partisi: 85 | shared hit=15.126, read=0 | scan fakta: 1.175 halaman | planning 77,32 ms | eksekusi 47,95 ms.

**B.3 — pruning berhasil.** Predikat `f.tanggal_key BETWEEN 20240101 AND 20240630` tidak mengubah hasil (EXCEPT dua arah = 0 baris), tetapi rencana kini hanya memuat 6 simpul `Seq Scan` (2024_01–2024_06).

- Partisi: 6 | shared hit=14.187, read=0 | scan fakta: 304 halaman | planning 14,99 ms | eksekusi 29,03 ms.

| Aspek | B.2 | B.3 | Selisih |
|---|---:|---:|---:|
| Partisi | 85 | 6 | −79 |
| Halaman total | 15.126 | 14.187 | −939 |
| Halaman scan fakta | 1.175 | 304 | −871 |
| Planning | 77,32 ms | 14,99 ms | −62,33 ms |
| Eksekusi | 47,95 ms | 29,03 ms | −18,93 ms |

## Pengaruh Cache
Kedua rencana menunjukkan `shared read=0` (seluruh halaman dari cache). Pada eksekusi pertama setelah restart, sebagian halaman akan menjadi `shared read`. Jumlah halaman tidak berubah oleh cache; waktu bisa berubah drastis. Karena itu halaman dipakai sebagai pembanding utama.

## Perbandingan Northwind dan Star Query NusaMart (D.1–D.2)

| Aspek | Northwind (ternormalisasi) | NusaMart (star schema) |
|---|---|---|
| Jumlah join sampai kategori | 3 | 2 |
| Kedalaman rantai sampai kategori | 2 langkah | 1 langkah |
| Letak tanggal | kolom `order_date` di tabel `orders` | dimensi `dim_tanggal` |
| Nilai penjualan | dihitung saat query | tersimpan sebagai measure `subtotal` |

Hasil star query NusaMart (nilai penjualan per kategori per tahun):

| Kategori | 2024 | 2025 |
|---|---:|---:|
| (tanpa kategori) | 67.480.867,49 | 53.089.510,31 |
| Elektronik | 1.669.832.119,37 | 1.489.116.794,31 |
| Makanan | 4.695.287.422,39 | 4.649.350.378,75 |
| Makanan dan Minuman | 324.606,54 | 446.919,27 |
| Minuman | 3.199.415.082,19 | 3.037.938.452,60 |
| Perawatan Diri | 3.159.305.361,74 | 3.071.750.407,90 |
| Rumah Tangga | 3.216.516.667,99 | 3.079.293.303,00 |

Perbandingan waktu tidak bermakna karena Northwind kecil. Yang dibandingkan adalah bentuk query: berapa banyak yang harus diketahui penulis query tentang struktur basis data sebelum dapat menjawab satu pertanyaan sederhana.

## Apa yang Dibeli dan Apa yang Dibayar

| Tindakan | Yang dibeli | Yang dibayar |
|---|---|---|
| Partisi bulanan | Kemungkinan tidak membaca partisi di luar rentang (85 → 6; scan fakta 1.175 → 304 halaman) | Perencana lebih berat, syarat predikat pada kunci partisi, partisi DEFAULT wajib ada |
| Indeks pada tabel terpartisi | Pencarian selektif tanpa membaca seluruh partisi | Ruang indeks per partisi dan pemeliharaan setiap pemuatan |
| Aggregate table | Waktu baca sangat kecil (ratusan baris) | Ruang, waktu pemuatan tambahan, kewajiban menyegarkan sebagian |
| Materialized view | Kode ringkas | Penyegaran penuh selalu menghitung ulang seluruh isi, mengunci pembaca kecuali CONCURRENTLY |
