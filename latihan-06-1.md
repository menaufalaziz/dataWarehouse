# Laporan Praktikum Modul 06 — Latihan 6.1: Memprediksi Tindakan Terbaik untuk Pola Filter Berbeda

## Identitas

- Nama : Naufal Aziz Ferdian
- Nim : 124450116
- Kelas: Pergudangan Data
- Tanggal: 2 November 2026

## Tujuan

Memprediksi tindakan optimisasi yang paling menguntungkan — partisi, indeks, aggregate table, atau tidak sama sekali — untuk empat pola filter, lalu menguji prediksi tersebut dengan `EXPLAIN (ANALYZE, BUFFERS)` dan menjelaskan selisih antara prediksi dan hasil.

## Lingkungan Praktikum

| Objek | Keadaan |
|-------|---------|
| Dataset | NusaMart sedang (seed 42), 5.000.001 item transaksi |
| Server | `source` (`nusamart_oltp`, `northwind`) dan `dw` (`nusamart_dw`), PostgreSQL 17 |
| Fakta sebelum partisi | 4.894.762 baris; heap 881 MB (112.768 halaman); indeks 68 MB |
| Fakta sesudah partisi | 85 partisi (84 bulan + DEFAULT); heap ±448 MB; ±2.400 halaman/partisi |
| Rentang data | 2024-01 s.d. 2025-12 (**24 bulan**, bukan 36) |
| `mart.agg_penjualan_bulanan` | 1.043 baris; 200 kB |
| `mart.mv_penjualan_bulanan` | 1.043 baris; 216 kB |
| Indeks tambahan | `ix_fp_toko_tanggal (toko_key, tanggal_key)` — 36 MB total 85 partisi |

**Protokol pengukuran:** setiap query dijalankan 3×, dicatat eksekusi 1 dan 3. Pembanding adalah **halaman** (`shared hit + shared read`), bukan detik. Halaman dibaca **per simpul**, bukan hanya total — pada query dengan join ke `dim_produk`, `Index Scan using dim_produk_pkey` berjalan sekali per baris fakta dan sering mendominasi total (B.3: 692.022 dari 706.448 halaman). Angka "halaman fakta" di bawah adalah subtree `Parallel Seq Scan`/`Parallel Append`, yang mengisolasi efek tindakan.

## Langkah dan Hasil

### Ringkasan prediksi (ditulis sebelum pengujian)

| # | Pola | Prediksi | Alasan singkat |
|---|------|----------|----------------|
| 1 | Laporan bulanan, satu bulan terakhir | **Partisi** (agregat sebagai bonus) | Pruning 1 dari 85 partisi; selectivity 1/24 terlalu rendah untuk indeks |
| 2 | Cari satu nomor struk | **Indeks** (idealnya UNIQUE) — bukan partisi | Point lookup; filter tidak menyentuh `tanggal_key`, partisi tidak memangkas dan justru menambah 85 simpul |
| 3 | Dashboard total 3 tahun per kategori | **Aggregate table** (atau MV) | Filter menutupi seluruh tabel; partisi dan indeks sama-sama tidak memangkas |
| 4 | Satu produk sepanjang riwayat | **Indeks pada `produk_key`** — dengan catatan; bisa berakhir "tidak sama sekali" | Selectivity ±0,3%, tapi baris tersebar di 24 partisi sehingga indeks harus menyentuh 24 partisi |

### Pola 1 — Laporan bulanan yang selalu meminta satu bulan terakhir

**Prediksi:** partisi bulanan menang; indeks tidak terpakai; aggregate table hanya bila grain laporan persis kategori × provinsi × bulan.

**Alasan:**
- Selectivity 1/24 (≈ 4,2%) — di bawah ambang di mana seq scan masih menang pada tabel padat. Indeks B-tree pada `tanggal_key` akan membaca ±204.000 entri indeks + heap fetch acak; seq scan satu partisi hanya 2.400 halaman berurutan.
- Predikat wajib menyentuh `f.tanggal_key`. Menyaring lewat `dt.tanggal` saja membuat pruning gagal (B.2: 85 partisi terbaca).
- `ix_fp_toko_tanggal (toko_key, tanggal_key)` tidak terpakai karena kolom depan adalah `toko_key` — predikatnya tanggal, bukan toko.

**Query uji:**
```sql
-- @dw
EXPLAIN (ANALYZE, BUFFERS)
SELECT dp.kategori, SUM(f.subtotal) AS nilai
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_produk  dp ON dp.produk_key = f.produk_key
WHERE  f.tanggal_key BETWEEN 20251201 AND 20251231   -- kunci partisi
GROUP  BY 1;
```

**Perkiraan halaman:** subtree fakta ±**2.400** (1 partisi); total simpul teratas ±206.000 karena `dim_produk` di-scan sekali per ±204.000 baris fakta. Tanpa partisi: 112.768 halaman fakta.


	QUERY PLAN
1	Finalize GroupAggregate  (cost=10596.37..10609.76 rows=5 width=42) (actual time=31.697..34.316 rows=6 loops=1)
2	  Group Key: dp.kategori
3	  Buffers: shared hit=5844 read=2664
4	  ->  Gather Merge  (cost=10596.37..10609.62 rows=10 width=42) (actual time=31.437..34.276 rows=18 loops=1)
5	        Workers Planned: 2
6	        Workers Launched: 2
7	        Buffers: shared hit=5844 read=2664
8	        ->  Partial GroupAggregate  (cost=9596.35..9608.44 rows=5 width=42) (actual time=26.710..27.241 rows=6 loops=3)
9	              Group Key: dp.kategori
10	              Buffers: shared hit=5844 read=2664
11	              ->  Sort  (cost=9596.35..9600.36 rows=1604 width=18) (actual time=26.647..26.751 rows=1283 loops=3)
12	                    Sort Key: dp.kategori
13	                    Sort Method: quicksort  Memory: 96kB
14	                    Buffers: shared hit=5844 read=2664
15	                    Worker 0:  Sort Method: quicksort  Memory: 100kB
16	                    Worker 1:  Sort Method: quicksort  Memory: 99kB
17	                    ->  Parallel Hash Join  (cost=108.26..9510.96 rows=1604 width=18) (actual time=4.329..25.698 rows=1283 loops=3)
18	                          Hash Cond: (dp.produk_key = f.produk_key)
19	                          Buffers: shared hit=5768 read=2664
20	                          ->  Parallel Seq Scan on dim_produk dp  (cost=0.00..9112.01 rows=75001 width=14) (actual time=0.925..12.221 rows=60001 loops=3)
21	                                Buffers: shared hit=5698 read=2664
22	                          ->  Parallel Hash  (cost=79.96..79.96 rows=2264 width=12) (actual time=0.967..0.967 rows=1283 loops=3)
23	                                Buckets: 4096  Batches: 1  Memory Usage: 224kB
24	                                Buffers: shared hit=46
25	                                ->  Parallel Seq Scan on fakta_penjualan_2025_12 f  (cost=0.00..79.96 rows=2264 width=12) (actual time=0.022..1.408 rows=3849 loops=1)
26	                                      Filter: ((tanggal_key >= 20251201) AND (tanggal_key <= 20251231))
27	                                      Buffers: shared hit=46
28	Planning:
29	  Buffers: shared hit=597
30	Planning Time: 2.582 ms
31	Execution Time: 34.504 ms
31 baris

Kueri berhasil dijalankan.
localhost:5444 (PostgreSQL)
nusamart_dw
pemilik



### Pola 2 — Pencarian satu nomor struk tertentu

**Prediksi:** indeks menang telak; partisi **merugikan** di sini.

**Alasan:**

- Point lookup = selectivity 1 baris dari 4,89 juta. Seq scan 112.768 halaman; indeks ±4 halaman (3 level indeks + 1 heap).
- Filter `nomor_struk = '...'` **tidak menyentuh `tanggal_key`** → perencana tidak punya dasar memangkas. `Append` atas 85 partisi, tiap partisi index scan atau seq scan.
- Bila indeks dibuat pada tabel berpartisi, PostgreSQL membuatnya **per partisi** (tidak ada global index di PG 17). Pencarian menyentuh 85 indeks → ±340 halaman, bukan 4. Ini harga partisi yang harus dibayar pada point lookup.

**Catatan penting sebelum menguji:** periksa dulu apakah fakta menyimpan kunci struk. Jalankan `\d gudang.fakta_penjualan`. Bila fakta hanya berisi surrogate key (`tanggal_key, produk_key, toko_key, kuantitas, subtotal`), **nomor struk tidak ada di fakta** — pencarian struk memang bukan beban gudang, melainkan beban `nusamart_oltp`. Dalam kasus itu jawabannya **"tidak sama sekali"** untuk fakta, dan itu temuan yang layak dilaporkan.

**Query uji (bila kolomnya ada — sesuaikan namanya):**

```sql
-- @dw
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM gudang.fakta_penjualan WHERE transaksi_id = 1234567;
```

**Perkiraan halaman:** dengan indeks UNIQUE ±**4**; tanpa indeks 112.768; terpartisi tanpa predikat tanggal dan tanpa indeks ±112.768 + ongkos 85 simpul.

**Hasil aktual:**
UERY PLAN
1	Append  (cost=0.00..2379.07 rows=109 width=115) (actual time=12.644..12.671 rows=0 loops=1)
2	  Buffers: shared hit=1156
3	  ->  Seq Scan on fakta_penjualan_2020_01 fakta_penjualan_1  (cost=0.00..0.00 rows=1 width=158) (actual time=0.015..0.015 rows=0 loops=1)
4	        Filter: (transaksi_id = 1234567)
5	  ->  Seq Scan on fakta_penjualan_2020_02 fakta_penjualan_2  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.003 rows=0 loops=1)
6	        Filter: (transaksi_id = 1234567)
7	  ->  Seq Scan on fakta_penjualan_2020_03 fakta_penjualan_3  (cost=0.00..0.00 rows=1 width=158) (actual time=0.005..0.006 rows=0 loops=1)
8	        Filter: (transaksi_id = 1234567)
9	  ->  Seq Scan on fakta_penjualan_2020_04 fakta_penjualan_4  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
10	        Filter: (transaksi_id = 1234567)
11	  ->  Seq Scan on fakta_penjualan_2020_05 fakta_penjualan_5  (cost=0.00..0.00 rows=1 width=158) (actual time=0.005..0.005 rows=0 loops=1)
12	        Filter: (transaksi_id = 1234567)
13	  ->  Seq Scan on fakta_penjualan_2020_06 fakta_penjualan_6  (cost=0.00..0.00 rows=1 width=158) (actual time=0.009..0.009 rows=0 loops=1)
14	        Filter: (transaksi_id = 1234567)
15	  ->  Seq Scan on fakta_penjualan_2020_07 fakta_penjualan_7  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
16	        Filter: (transaksi_id = 1234567)
17	  ->  Seq Scan on fakta_penjualan_2020_08 fakta_penjualan_8  (cost=0.00..0.00 rows=1 width=158) (actual time=0.005..0.005 rows=0 loops=1)
18	        Filter: (transaksi_id = 1234567)
19	  ->  Seq Scan on fakta_penjualan_2020_09 fakta_penjualan_9  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
20	        Filter: (transaksi_id = 1234567)
21	  ->  Seq Scan on fakta_penjualan_2020_10 fakta_penjualan_10  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
22	        Filter: (transaksi_id = 1234567)
23	  ->  Seq Scan on fakta_penjualan_2020_11 fakta_penjualan_11  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.004 rows=0 loops=1)
24	        Filter: (transaksi_id = 1234567)
25	  ->  Seq Scan on fakta_penjualan_2020_12 fakta_penjualan_12  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.003 rows=0 loops=1)
26	        Filter: (transaksi_id = 1234567)
27	  ->  Seq Scan on fakta_penjualan_2021_01 fakta_penjualan_13  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
28	        Filter: (transaksi_id = 1234567)
29	  ->  Seq Scan on fakta_penjualan_2021_02 fakta_penjualan_14  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.005 rows=0 loops=1)
30	        Filter: (transaksi_id = 1234567)
31	  ->  Seq Scan on fakta_penjualan_2021_03 fakta_penjualan_15  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
32	        Filter: (transaksi_id = 1234567)
33	  ->  Seq Scan on fakta_penjualan_2021_04 fakta_penjualan_16  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.004 rows=0 loops=1)
34	        Filter: (transaksi_id = 1234567)
35	  ->  Seq Scan on fakta_penjualan_2021_05 fakta_penjualan_17  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
36	        Filter: (transaksi_id = 1234567)
37	  ->  Seq Scan on fakta_penjualan_2021_06 fakta_penjualan_18  (cost=0.00..0.00 rows=1 width=158) (actual time=0.001..0.002 rows=0 loops=1)
38	        Filter: (transaksi_id = 1234567)
39	  ->  Seq Scan on fakta_penjualan_2021_07 fakta_penjualan_19  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.004 rows=0 loops=1)
40	        Filter: (transaksi_id = 1234567)
41	  ->  Seq Scan on fakta_penjualan_2021_08 fakta_penjualan_20  (cost=0.00..0.00 rows=1 width=158) (actual time=0.009..0.010 rows=0 loops=1)
42	        Filter: (transaksi_id = 1234567)
43	  ->  Seq Scan on fakta_penjualan_2021_09 fakta_penjualan_21  (cost=0.00..0.00 rows=1 width=158) (actual time=0.007..0.007 rows=0 loops=1)
44	        Filter: (transaksi_id = 1234567)
45	  ->  Seq Scan on fakta_penjualan_2021_10 fakta_penjualan_22  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
46	        Filter: (transaksi_id = 1234567)
47	  ->  Seq Scan on fakta_penjualan_2021_11 fakta_penjualan_23  (cost=0.00..0.00 rows=1 width=158) (actual time=0.001..0.001 rows=0 loops=1)
48	        Filter: (transaksi_id = 1234567)
49	  ->  Seq Scan on fakta_penjualan_2021_12 fakta_penjualan_24  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.004 rows=0 loops=1)
50	        Filter: (transaksi_id = 1234567)
51	  ->  Seq Scan on fakta_penjualan_2022_01 fakta_penjualan_25  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
52	        Filter: (transaksi_id = 1234567)
53	  ->  Seq Scan on fakta_penjualan_2022_02 fakta_penjualan_26  (cost=0.00..0.00 rows=1 width=158) (actual time=0.001..0.002 rows=0 loops=1)
54	        Filter: (transaksi_id = 1234567)
55	  ->  Seq Scan on fakta_penjualan_2022_03 fakta_penjualan_27  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.004 rows=0 loops=1)
56	        Filter: (transaksi_id = 1234567)
57	  ->  Seq Scan on fakta_penjualan_2022_04 fakta_penjualan_28  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
58	        Filter: (transaksi_id = 1234567)
59	  ->  Seq Scan on fakta_penjualan_2022_05 fakta_penjualan_29  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.004 rows=0 loops=1)
60	        Filter: (transaksi_id = 1234567)
61	  ->  Seq Scan on fakta_penjualan_2022_06 fakta_penjualan_30  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.004 rows=0 loops=1)
62	        Filter: (transaksi_id = 1234567)
63	  ->  Seq Scan on fakta_penjualan_2022_07 fakta_penjualan_31  (cost=0.00..0.00 rows=1 width=158) (actual time=0.001..0.001 rows=0 loops=1)
64	        Filter: (transaksi_id = 1234567)
65	  ->  Seq Scan on fakta_penjualan_2022_08 fakta_penjualan_32  (cost=0.00..0.00 rows=1 width=158) (actual time=0.005..0.005 rows=0 loops=1)
66	        Filter: (transaksi_id = 1234567)
67	  ->  Seq Scan on fakta_penjualan_2022_09 fakta_penjualan_33  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
68	        Filter: (transaksi_id = 1234567)
69	  ->  Seq Scan on fakta_penjualan_2022_10 fakta_penjualan_34  (cost=0.00..0.00 rows=1 width=158) (actual time=0.001..0.002 rows=0 loops=1)
70	        Filter: (transaksi_id = 1234567)
71	  ->  Seq Scan on fakta_penjualan_2022_11 fakta_penjualan_35  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.004 rows=0 loops=1)
72	        Filter: (transaksi_id = 1234567)
73	  ->  Seq Scan on fakta_penjualan_2022_12 fakta_penjualan_36  (cost=0.00..0.00 rows=1 width=158) (actual time=0.001..0.002 rows=0 loops=1)
74	        Filter: (transaksi_id = 1234567)
75	  ->  Seq Scan on fakta_penjualan_2023_01 fakta_penjualan_37  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.004 rows=0 loops=1)
76	        Filter: (transaksi_id = 1234567)
77	  ->  Seq Scan on fakta_penjualan_2023_02 fakta_penjualan_38  (cost=0.00..0.00 rows=1 width=158) (actual time=0.001..0.001 rows=0 loops=1)
78	        Filter: (transaksi_id = 1234567)
79	  ->  Seq Scan on fakta_penjualan_2023_03 fakta_penjualan_39  (cost=0.00..0.00 rows=1 width=158) (actual time=0.001..0.001 rows=0 loops=1)
80	        Filter: (transaksi_id = 1234567)
81	  ->  Seq Scan on fakta_penjualan_2023_04 fakta_penjualan_40  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.004 rows=0 loops=1)
82	        Filter: (transaksi_id = 1234567)
83	  ->  Seq Scan on fakta_penjualan_2023_05 fakta_penjualan_41  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
84	        Filter: (transaksi_id = 1234567)
85	  ->  Seq Scan on fakta_penjualan_2023_06 fakta_penjualan_42  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
86	        Filter: (transaksi_id = 1234567)
87	  ->  Seq Scan on fakta_penjualan_2023_07 fakta_penjualan_43  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.004 rows=0 loops=1)
88	        Filter: (transaksi_id = 1234567)
89	  ->  Seq Scan on fakta_penjualan_2023_08 fakta_penjualan_44  (cost=0.00..0.00 rows=1 width=158) (actual time=0.001..0.001 rows=0 loops=1)
90	        Filter: (transaksi_id = 1234567)
91	  ->  Seq Scan on fakta_penjualan_2023_09 fakta_penjualan_45  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.004 rows=0 loops=1)
92	        Filter: (transaksi_id = 1234567)
93	  ->  Seq Scan on fakta_penjualan_2023_10 fakta_penjualan_46  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
94	        Filter: (transaksi_id = 1234567)
95	  ->  Seq Scan on fakta_penjualan_2023_11 fakta_penjualan_47  (cost=0.00..0.00 rows=1 width=158) (actual time=0.001..0.001 rows=0 loops=1)
96	        Filter: (transaksi_id = 1234567)
97	  ->  Seq Scan on fakta_penjualan_2023_12 fakta_penjualan_48  (cost=0.00..0.00 rows=1 width=158) (actual time=0.005..0.005 rows=0 loops=1)
98	        Filter: (transaksi_id = 1234567)
99	  ->  Seq Scan on fakta_penjualan_2024_01 fakta_penjualan_49  (cost=0.00..102.36 rows=2 width=61) (actual time=0.723..0.723 rows=0 loops=1)
100	        Filter: (transaksi_id = 1234567)
101	        Rows Removed by Filter: 4189
102	        Buffers: shared hit=50
103	  ->  Seq Scan on fakta_penjualan_2024_02 fakta_penjualan_50  (cost=0.00..93.01 rows=2 width=61) (actual time=0.614..0.614 rows=0 loops=1)
104	        Filter: (transaksi_id = 1234567)
105	        Rows Removed by Filter: 3841
106	        Buffers: shared hit=45
107	  ->  Seq Scan on fakta_penjualan_2024_03 fakta_penjualan_51  (cost=0.00..105.08 rows=2 width=61) (actual time=0.668..0.668 rows=0 loops=1)
108	        Filter: (transaksi_id = 1234567)
109	        Rows Removed by Filter: 4326
110	        Buffers: shared hit=51
111	  ->  Seq Scan on fakta_penjualan_2024_04 fakta_penjualan_52  (cost=0.00..90.05 rows=2 width=61) (actual time=0.550..0.550 rows=0 loops=1)
112	        Filter: (transaksi_id = 1234567)
113	        Rows Removed by Filter: 3684
114	        Buffers: shared hit=44
115	  ->  Seq Scan on fakta_penjualan_2024_05 fakta_penjualan_53  (cost=0.00..101.08 rows=2 width=61) (actual time=0.549..0.549 rows=0 loops=1)
116	        Filter: (transaksi_id = 1234567)
117	        Rows Removed by Filter: 4166
118	        Buffers: shared hit=49
119	  ->  Seq Scan on fakta_penjualan_2024_06 fakta_penjualan_54  (cost=0.00..96.44 rows=2 width=61) (actual time=0.510..0.510 rows=0 loops=1)
120	        Filter: (transaksi_id = 1234567)
121	        Rows Removed by Filter: 3955
122	        Buffers: shared hit=47
123	  ->  Seq Scan on fakta_penjualan_2024_07 fakta_penjualan_55  (cost=0.00..107.04 rows=2 width=61) (actual time=0.553..0.553 rows=0 loops=1)
124	        Filter: (transaksi_id = 1234567)
125	        Rows Removed by Filter: 4403
126	        Buffers: shared hit=52
127	  ->  Seq Scan on fakta_penjualan_2024_08 fakta_penjualan_56  (cost=0.00..96.94 rows=2 width=61) (actual time=0.526..0.527 rows=0 loops=1)
128	        Filter: (transaksi_id = 1234567)
129	        Rows Removed by Filter: 3995
130	        Buffers: shared hit=47
131	  ->  Seq Scan on fakta_penjualan_2024_09 fakta_penjualan_57  (cost=0.00..93.03 rows=2 width=61) (actual time=0.475..0.475 rows=0 loops=1)
132	        Filter: (transaksi_id = 1234567)
133	        Rows Removed by Filter: 3842
134	        Buffers: shared hit=45
135	  ->  Seq Scan on fakta_penjualan_2024_10 fakta_penjualan_58  (cost=0.00..102.97 rows=2 width=61) (actual time=0.576..0.576 rows=0 loops=1)
136	        Filter: (transaksi_id = 1234567)
137	        Rows Removed by Filter: 4238
138	        Buffers: shared hit=50
139	  ->  Seq Scan on fakta_penjualan_2024_11 fakta_penjualan_59  (cost=0.00..102.68 rows=2 width=61) (actual time=0.538..0.538 rows=0 loops=1)
140	        Filter: (transaksi_id = 1234567)
141	        Rows Removed by Filter: 4214
142	        Buffers: shared hit=50
143	  ->  Seq Scan on fakta_penjualan_2024_12 fakta_penjualan_60  (cost=0.00..96.30 rows=2 width=61) (actual time=0.497..0.497 rows=0 loops=1)
144	        Filter: (transaksi_id = 1234567)
145	        Rows Removed by Filter: 3944
146	        Buffers: shared hit=47
147	  ->  Seq Scan on fakta_penjualan_2025_01 fakta_penjualan_61  (cost=0.00..101.21 rows=2 width=61) (actual time=0.531..0.531 rows=0 loops=1)
148	        Filter: (transaksi_id = 1234567)
149	        Rows Removed by Filter: 4177
150	        Buffers: shared hit=49
151	  ->  Seq Scan on fakta_penjualan_2025_02 fakta_penjualan_62  (cost=0.00..90.74 rows=2 width=61) (actual time=0.444..0.444 rows=0 loops=1)
152	        Filter: (transaksi_id = 1234567)
153	        Rows Removed by Filter: 3739
154	        Buffers: shared hit=44
155	  ->  Seq Scan on fakta_penjualan_2025_03 fakta_penjualan_63  (cost=0.00..101.15 rows=2 width=61) (actual time=0.500..0.500 rows=0 loops=1)
156	        Filter: (transaksi_id = 1234567)
157	        Rows Removed by Filter: 4172
158	        Buffers: shared hit=49
159	  ->  Seq Scan on fakta_penjualan_2025_04 fakta_penjualan_64  (cost=0.00..103.28 rows=2 width=61) (actual time=0.507..0.507 rows=0 loops=1)
160	        Filter: (transaksi_id = 1234567)
161	        Rows Removed by Filter: 4262
162	        Buffers: shared hit=50
163	  ->  Seq Scan on fakta_penjualan_2025_05 fakta_penjualan_65  (cost=0.00..102.36 rows=2 width=61) (actual time=0.484..0.484 rows=0 loops=1)
164	        Filter: (transaksi_id = 1234567)
165	        Rows Removed by Filter: 4189
166	        Buffers: shared hit=50
167	  ->  Seq Scan on fakta_penjualan_2025_06 fakta_penjualan_66  (cost=0.00..95.16 rows=2 width=61) (actual time=0.426..0.426 rows=0 loops=1)
168	        Filter: (transaksi_id = 1234567)
169	        Rows Removed by Filter: 3933
170	        Buffers: shared hit=46
171	  ->  Seq Scan on fakta_penjualan_2025_07 fakta_penjualan_67  (cost=0.00..103.11 rows=2 width=61) (actual time=0.448..0.448 rows=0 loops=1)
172	        Filter: (transaksi_id = 1234567)
173	        Rows Removed by Filter: 4249
174	        Buffers: shared hit=50
175	  ->  Seq Scan on fakta_penjualan_2025_08 fakta_penjualan_68  (cost=0.00..101.14 rows=2 width=61) (actual time=0.489..0.489 rows=0 loops=1)
176	        Filter: (transaksi_id = 1234567)
177	        Rows Removed by Filter: 4171
178	        Buffers: shared hit=49
179	  ->  Seq Scan on fakta_penjualan_2025_09 fakta_penjualan_69  (cost=0.00..96.54 rows=2 width=61) (actual time=0.464..0.464 rows=0 loops=1)
180	        Filter: (transaksi_id = 1234567)
181	        Rows Removed by Filter: 3963
182	        Buffers: shared hit=47
183	  ->  Seq Scan on fakta_penjualan_2025_10 fakta_penjualan_70  (cost=0.00..100.40 rows=2 width=61) (actual time=0.434..0.434 rows=0 loops=1)
184	        Filter: (transaksi_id = 1234567)
185	        Rows Removed by Filter: 4112
186	        Buffers: shared hit=49
187	  ->  Seq Scan on fakta_penjualan_2025_11 fakta_penjualan_71  (cost=0.00..102.36 rows=2 width=61) (actual time=0.458..0.458 rows=0 loops=1)
188	        Filter: (transaksi_id = 1234567)
189	        Rows Removed by Filter: 4189
190	        Buffers: shared hit=50
191	  ->  Seq Scan on fakta_penjualan_2025_12 fakta_penjualan_72  (cost=0.00..94.11 rows=2 width=61) (actual time=0.415..0.415 rows=0 loops=1)
192	        Filter: (transaksi_id = 1234567)
193	        Rows Removed by Filter: 3849
194	        Buffers: shared hit=46
195	  ->  Seq Scan on fakta_penjualan_2026_01 fakta_penjualan_73  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
196	        Filter: (transaksi_id = 1234567)
197	  ->  Seq Scan on fakta_penjualan_2026_02 fakta_penjualan_74  (cost=0.00..0.00 rows=1 width=158) (actual time=0.013..0.013 rows=0 loops=1)
198	        Filter: (transaksi_id = 1234567)
199	  ->  Seq Scan on fakta_penjualan_2026_03 fakta_penjualan_75  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
200	        Filter: (transaksi_id = 1234567)
201	  ->  Seq Scan on fakta_penjualan_2026_04 fakta_penjualan_76  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
202	        Filter: (transaksi_id = 1234567)
203	  ->  Seq Scan on fakta_penjualan_2026_05 fakta_penjualan_77  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.004 rows=0 loops=1)
204	        Filter: (transaksi_id = 1234567)
205	  ->  Seq Scan on fakta_penjualan_2026_06 fakta_penjualan_78  (cost=0.00..0.00 rows=1 width=158) (actual time=0.006..0.006 rows=0 loops=1)
206	        Filter: (transaksi_id = 1234567)
207	  ->  Seq Scan on fakta_penjualan_2026_07 fakta_penjualan_79  (cost=0.00..0.00 rows=1 width=158) (actual time=0.020..0.020 rows=0 loops=1)
208	        Filter: (transaksi_id = 1234567)
209	  ->  Seq Scan on fakta_penjualan_2026_08 fakta_penjualan_80  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
210	        Filter: (transaksi_id = 1234567)
211	  ->  Seq Scan on fakta_penjualan_2026_09 fakta_penjualan_81  (cost=0.00..0.00 rows=1 width=158) (actual time=0.015..0.015 rows=0 loops=1)
212	        Filter: (transaksi_id = 1234567)
213	  ->  Seq Scan on fakta_penjualan_2026_10 fakta_penjualan_82  (cost=0.00..0.00 rows=1 width=158) (actual time=0.007..0.007 rows=0 loops=1)
214	        Filter: (transaksi_id = 1234567)
215	  ->  Seq Scan on fakta_penjualan_2026_11 fakta_penjualan_83  (cost=0.00..0.00 rows=1 width=158) (actual time=0.002..0.002 rows=0 loops=1)
216	        Filter: (transaksi_id = 1234567)
217	  ->  Seq Scan on fakta_penjualan_2026_12 fakta_penjualan_84  (cost=0.00..0.00 rows=1 width=158) (actual time=0.001..0.002 rows=0 loops=1)
218	        Filter: (transaksi_id = 1234567)
219	  ->  Seq Scan on fakta_penjualan_lain fakta_penjualan_85  (cost=0.00..0.00 rows=1 width=158) (actual time=0.004..0.004 rows=0 loops=1)
220	        Filter: (transaksi_id = 1234567)
221	Planning:
222	  Buffers: shared hit=3660
223	Planning Time: 10.541 ms
224	Execution Time: 13.670 ms
224 baris

Kueri berhasil dijalankan.
localhost:5444 (PostgreSQL)
nusamart_dw

**Selisih & penjelasan:** `<isi — bila rencana memuat Append 85 partisi, itu bukti langsung bahwa partisi tidak membantu point lookup non-tanggal>`

### Pola 3 — Dashboard total tiga tahun terakhir per kategori

**Prediksi:** aggregate table (atau materialized view). Partisi dan indeks tidak memangkas.

**Alasan:**

- Data hanya mencakup **24 bulan**, jadi "tiga tahun terakhir" = **seluruh tabel**. Tidak ada yang bisa dipangkas — partisi membaca 24 partisi (±57.600 halaman), ongkos `Append` 24 simpul ditanggung tanpa manfaat.
- Indeks tidak terpakai: selectivity ≈ 100%, perencana benar memilih seq scan.
- Aggregate table menjawab dengan 1.043 baris (36 halaman), MV dengan 6 halaman — keduanya empat orde lebih kecil dari 57.600.

**Query uji:**

```sql
-- @dw
-- (a) langsung ke fakta
EXPLAIN (ANALYZE, BUFFERS)
SELECT dp.kategori, SUM(f.subtotal) AS nilai
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_produk dp ON dp.produk_key = f.produk_key
WHERE  f.tanggal_key BETWEEN 20240101 AND 20261231
GROUP  BY 1;

-- (b) lewat aggregate table
EXPLAIN (ANALYZE, BUFFERS)
SELECT kategori, SUM(nilai_penjualan) AS nilai
FROM   mart.agg_penjualan_bulanan
WHERE  tahun_bulan BETWEEN 202401 AND 202612
GROUP  BY 1;

-- (c) lewat materialized view
EXPLAIN (ANALYZE, BUFFERS)
SELECT kategori, SUM(nilai_penjualan) AS nilai
FROM   mart.mv_penjualan_bulanan
WHERE  tahun_bulan BETWEEN 202401 AND 202612
GROUP  BY 1;
```

**Perkiraan halaman:** (a) fakta ±**57.600** + `dim_produk` ±4,89 juta → total ±4,9 juta halaman; (b) ±**36**; (c) ±**6**.

**Hasil aktual:** 

Hasil (3)PesanRencana Eksekusi
Kueri · Gudang · nusamart_dw
Hasil 1
QUERY PLAN
1	Finalize GroupAggregate  (cost=13499.27..13500.57 rows=5 width=42) (actual time=94.477..98.905 rows=7 loops=1)
2	  Group Key: dp.kategori
3	  Buffers: shared hit=6993 read=2567
4	  ->  Gather Merge  (cost=13499.27..13500.44 rows=10 width=42) (actual time=94.434..98.844 rows=19 loops=1)
5	        Workers Planned: 2
6	        Workers Launched: 2
7	        Buffers: shared hit=6993 read=2567
8	        ->  Sort  (cost=12499.25..12499.26 rows=5 width=42) (actual time=87.799..87.822 rows=6 loops=3)
9	              Sort Key: dp.kategori
10	              Sort Method: quicksort  Memory: 25kB
11	              Buffers: shared hit=6993 read=2567
12	              Worker 0:  Sort Method: quicksort  Memory: 25kB
13	              Worker 1:  Sort Method: quicksort  Memory: 25kB
14	              ->  Partial HashAggregate  (cost=12499.13..12499.19 rows=5 width=42) (actual time=87.746..87.771 rows=6 loops=3)
15	                    Group Key: dp.kategori
16	                    Batches: 1  Memory Usage: 24kB
17	                    Buffers: shared hit=6975 read=2567
18	                    Worker 0:  Batches: 1  Memory Usage: 24kB
19	                    Worker 1:  Batches: 1  Memory Usage: 24kB
20	                    ->  Parallel Hash Join  (cost=2732.24..12295.35 rows=40756 width=18) (actual time=34.012..71.924 rows=32601 loops=3)
21	                          Hash Cond: (dp.produk_key = f.produk_key)
22	                          Buffers: shared hit=6975 read=2567
23	                          ->  Parallel Seq Scan on dim_produk dp  (cost=0.00..9112.01 rows=75001 width=14) (actual time=1.401..12.083 rows=60001 loops=3)
24	                                Buffers: shared hit=5795 read=2567
25	                          ->  Parallel Hash  (cost=2222.71..2222.71 rows=40762 width=12) (actual time=30.974..30.988 rows=32601 loops=3)
26	                                Buckets: 131072  Batches: 1  Memory Usage: 5664kB
27	                                Buffers: shared hit=1156
28	                                ->  Parallel Append  (cost=0.00..2222.71 rows=40762 width=12) (actual time=0.056..13.625 rows=32601 loops=3)
29	                                      Buffers: shared hit=1156
30	                                      ->  Seq Scan on fakta_penjualan_2026_01 f_25  (cost=0.00..0.00 rows=1 width=22) (actual time=0.017..0.022 rows=0 loops=1)
31	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
32	                                      ->  Seq Scan on fakta_penjualan_2026_02 f_26  (cost=0.00..0.00 rows=1 width=22) (actual time=0.009..0.009 rows=0 loops=1)
33	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
34	                                      ->  Seq Scan on fakta_penjualan_2026_03 f_27  (cost=0.00..0.00 rows=1 width=22) (actual time=0.008..0.008 rows=0 loops=1)
35	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
36	                                      ->  Seq Scan on fakta_penjualan_2026_04 f_28  (cost=0.00..0.00 rows=1 width=22) (actual time=0.006..0.006 rows=0 loops=1)
37	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
38	                                      ->  Seq Scan on fakta_penjualan_2026_05 f_29  (cost=0.00..0.00 rows=1 width=22) (actual time=0.006..0.006 rows=0 loops=1)
39	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
40	                                      ->  Seq Scan on fakta_penjualan_2026_06 f_30  (cost=0.00..0.00 rows=1 width=22) (actual time=0.008..0.008 rows=0 loops=1)
41	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
42	                                      ->  Seq Scan on fakta_penjualan_2026_07 f_31  (cost=0.00..0.00 rows=1 width=22) (actual time=0.005..0.005 rows=0 loops=1)
43	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
44	                                      ->  Seq Scan on fakta_penjualan_2026_08 f_32  (cost=0.00..0.00 rows=1 width=22) (actual time=0.008..0.008 rows=0 loops=1)
45	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
46	                                      ->  Seq Scan on fakta_penjualan_2026_09 f_33  (cost=0.00..0.00 rows=1 width=22) (actual time=0.013..0.013 rows=0 loops=1)
47	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
48	                                      ->  Seq Scan on fakta_penjualan_2026_10 f_34  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
49	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
50	                                      ->  Seq Scan on fakta_penjualan_2026_11 f_35  (cost=0.00..0.00 rows=1 width=22) (actual time=0.007..0.007 rows=0 loops=1)
51	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
52	                                      ->  Seq Scan on fakta_penjualan_2026_12 f_36  (cost=0.00..0.00 rows=1 width=22) (actual time=0.005..0.005 rows=0 loops=1)
53	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
54	                                      ->  Parallel Seq Scan on fakta_penjualan_2024_07 f_7  (cost=0.00..90.85 rows=2590 width=12) (actual time=0.013..1.393 rows=4403 loops=1)
55	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
56	                                            Buffers: shared hit=52
57	                                      ->  Parallel Seq Scan on fakta_penjualan_2024_03 f_3  (cost=0.00..89.17 rows=2545 width=12) (actual time=0.016..1.434 rows=4326 loops=1)
58	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
59	                                            Buffers: shared hit=51
60	                                      ->  Parallel Seq Scan on fakta_penjualan_2025_04 f_16  (cost=0.00..87.61 rows=2507 width=12) (actual time=0.004..1.310 rows=4262 loops=1)
61	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
62	                                            Buffers: shared hit=50
63	                                      ->  Parallel Seq Scan on fakta_penjualan_2025_07 f_19  (cost=0.00..87.49 rows=2499 width=12) (actual time=0.004..1.319 rows=4249 loops=1)
64	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
65	                                            Buffers: shared hit=50
66	                                      ->  Parallel Seq Scan on fakta_penjualan_2024_10 f_10  (cost=0.00..87.39 rows=2493 width=12) (actual time=0.008..1.269 rows=4238 loops=1)
67	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
68	                                            Buffers: shared hit=50
69	                                      ->  Parallel Seq Scan on fakta_penjualan_2024_11 f_11  (cost=0.00..87.18 rows=2479 width=12) (actual time=0.004..1.241 rows=4214 loops=1)
70	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
71	                                            Buffers: shared hit=50
72	                                      ->  Parallel Seq Scan on fakta_penjualan_2024_01 f_1  (cost=0.00..86.96 rows=2464 width=12) (actual time=0.006..1.249 rows=4189 loops=1)
73	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
74	                                            Buffers: shared hit=50
75	                                      ->  Parallel Seq Scan on fakta_penjualan_2025_05 f_17  (cost=0.00..86.96 rows=2464 width=12) (actual time=0.009..1.243 rows=4189 loops=1)
76	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
77	                                            Buffers: shared hit=50
78	                                      ->  Parallel Seq Scan on fakta_penjualan_2025_11 f_23  (cost=0.00..86.96 rows=2464 width=12) (actual time=0.007..1.208 rows=4189 loops=1)
79	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
80	                                            Buffers: shared hit=50
81	                                      ->  Parallel Seq Scan on fakta_penjualan_2025_01 f_13  (cost=0.00..85.86 rows=2457 width=12) (actual time=0.007..1.214 rows=4177 loops=1)
82	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
83	                                            Buffers: shared hit=49
84	                                      ->  Parallel Seq Scan on fakta_penjualan_2025_03 f_15  (cost=0.00..85.81 rows=2454 width=12) (actual time=0.004..1.186 rows=4172 loops=1)
85	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
86	                                            Buffers: shared hit=49
87	                                      ->  Parallel Seq Scan on fakta_penjualan_2025_08 f_20  (cost=0.00..85.80 rows=2454 width=12) (actual time=0.004..1.170 rows=4171 loops=1)
88	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
89	                                            Buffers: shared hit=49
90	                                      ->  Parallel Seq Scan on fakta_penjualan_2024_05 f_5  (cost=0.00..85.76 rows=2451 width=12) (actual time=0.007..1.215 rows=4166 loops=1)
91	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
92	                                            Buffers: shared hit=49
93	                                      ->  Parallel Seq Scan on fakta_penjualan_2025_10 f_22  (cost=0.00..85.28 rows=2419 width=12) (actual time=0.004..1.187 rows=4112 loops=1)
94	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
95	                                            Buffers: shared hit=49
96	                                      ->  Parallel Seq Scan on fakta_penjualan_2024_08 f_8  (cost=0.00..82.25 rows=2350 width=12) (actual time=0.005..0.380 rows=1332 loops=3)
97	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
98	                                            Buffers: shared hit=47
99	                                      ->  Parallel Seq Scan on fakta_penjualan_2025_09 f_21  (cost=0.00..81.97 rows=2331 width=12) (actual time=0.007..1.180 rows=3963 loops=1)
100	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
101	                                            Buffers: shared hit=47
102	                                      ->  Parallel Seq Scan on fakta_penjualan_2024_06 f_6  (cost=0.00..81.90 rows=2326 width=12) (actual time=0.004..1.089 rows=3955 loops=1)
103	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
104	                                            Buffers: shared hit=47
105	                                      ->  Parallel Seq Scan on fakta_penjualan_2024_12 f_12  (cost=0.00..81.80 rows=2320 width=12) (actual time=0.009..1.097 rows=3944 loops=1)
106	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
107	                                            Buffers: shared hit=47
108	                                      ->  Parallel Seq Scan on fakta_penjualan_2025_06 f_18  (cost=0.00..80.70 rows=2314 width=12) (actual time=0.007..1.147 rows=3933 loops=1)
109	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
110	                                            Buffers: shared hit=46
111	                                      ->  Parallel Seq Scan on fakta_penjualan_2025_12 f_24  (cost=0.00..79.96 rows=2264 width=12) (actual time=0.013..1.133 rows=3849 loops=1)
112	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
113	                                            Buffers: shared hit=46
114	                                      ->  Parallel Seq Scan on fakta_penjualan_2024_09 f_9  (cost=0.00..78.90 rows=2260 width=12) (actual time=0.004..1.161 rows=3842 loops=1)
115	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
116	                                            Buffers: shared hit=45
117	                                      ->  Parallel Seq Scan on fakta_penjualan_2024_02 f_2  (cost=0.00..78.89 rows=2259 width=12) (actual time=0.007..1.131 rows=3841 loops=1)
118	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
119	                                            Buffers: shared hit=45
120	                                      ->  Parallel Seq Scan on fakta_penjualan_2025_02 f_14  (cost=0.00..76.99 rows=2199 width=12) (actual time=0.008..1.169 rows=3739 loops=1)
121	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
122	                                            Buffers: shared hit=44
123	                                      ->  Parallel Seq Scan on fakta_penjualan_2024_04 f_4  (cost=0.00..76.51 rows=2167 width=12) (actual time=0.039..1.262 rows=3684 loops=1)
124	                                            Filter: ((tanggal_key >= 20240101) AND (tanggal_key <= 20261231))
125	                                            Buffers: shared hit=44
126	Planning:
127	  Buffers: shared hit=1453
128	Planning Time: 5.983 ms
129	Execution Time: 99.604 ms


	QUERY PLAN
1	HashAggregate  (cost=29.92..30.01 rows=7 width=43) (actual time=0.712..0.716 rows=7 loops=1)
2	  Group Key: kategori
3	  Batches: 1  Memory Usage: 24kB
4	  Buffers: shared hit=10
5	  ->  Seq Scan on agg_penjualan_bulanan  (cost=0.00..24.94 rows=996 width=19) (actual time=0.016..0.219 rows=996 loops=1)
6	        Filter: ((tahun_bulan >= 202401) AND (tahun_bulan <= 202612))
7	        Buffers: shared hit=10
8	Planning:
9	  Buffers: shared hit=36
10	Planning Time: 0.297 ms
11	Execution Time: 0.754 ms
11 baris

Hasil 3
QUERY PLAN
1	HashAggregate  (cost=35.92..36.01 rows=7 width=43) (actual time=0.700..0.704 rows=7 loops=1)
2	  Group Key: kategori
3	  Batches: 1  Memory Usage: 24kB
4	  Buffers: shared hit=16
5	  ->  Seq Scan on mv_penjualan_bulanan  (cost=0.00..30.94 rows=996 width=19) (actual time=0.015..0.214 rows=996 loops=1)
6	        Filter: ((tahun_bulan >= 202401) AND (tahun_bulan <= 202612))
7	        Buffers: shared hit=16
8	Planning:
9	  Buffers: shared hit=33 read=1 dirtied=2
10	Planning Time: 0.261 ms
11	Execution Time: 0.739 ms

**Selisih & penjelasan:** `<isi — perhatikan bahwa (a) didominasi dim_produk, dan bahwa MV lebih ramping dari aggregate table meski ukuran totalnya sedikit lebih besar (216 kB vs 200 kB), karena indeks UNIQUE-nya memuat kolom lebih sedikit>`

### Pola 4 — Analisis yang menyaring satu produk sepanjang seluruh riwayat

**Prediksi:** indeks pada `produk_key` menang **di halaman**, dengan catatan; "tidak sama sekali" adalah hasil yang mungkin dan sah.

**Alasan:**

- Satu produk dari ±300 ≈ 16.300 baris dari 4,89 juta = selectivity ±**0,33%**. Cukup tinggi untuk indeks.
- Tapi filter menyentuh **seluruh 24 bulan** → partisi tidak memangkas; rencana menjadi `Append` 24 partisi. Partisi netral (sedikit rugi karena perencanaan).
- 16.300 baris tersebar acak → 16.300 heap fetch acak + ±80 halaman indeks ≈ **16.400 halaman**, versus seq scan 24 partisi **57.600 halaman**. Menang di halaman ±3,5×.
- **Catatan:** pada disk HDD, 16.300 random reads bisa lebih lambat dari 57.600 sequential — inilah sebabnya modul membandingkan halaman, bukan detik.
- Aggregate table yang ada (grain kategori) **tidak bisa** menjawab per produk; membuat `agg_produk_bulanan` di luar lingkup modul.

**Query uji:**

```sql
-- @dw
EXPLAIN (ANALYZE, BUFFERS)
SELECT dt.tahun_bulan, SUM(f.subtotal) AS nilai
FROM   gudang.fakta_penjualan f
JOIN   gudang.dim_tanggal dt ON dt.tanggal_key = f.tanggal_key
WHERE  f.produk_key = 42
GROUP  BY 1
ORDER  BY 1;

-- lalu, bila rencana masih seq scan, paksa pembanding:
SET enable_seqscan = off;
EXPLAIN (ANALYZE, BUFFERS) /* query yang sama */;
RESET enable_seqscan;
```

**Perkiraan halaman:** seq scan 24 partisi ±**57.600**; index scan ±**16.400**; rencana bisa memilih seq scan bila statistik menunjukkan baris tersebar sangat merata dan buffer cache dingin.

**Hasil aktual:** 
QUERY PLAN
1	GroupAggregate  (cost=2458.80..2460.50 rows=85 width=36) (actual time=11.312..11.333 rows=0 loops=1)
2	  Group Key: dt.tahun_bulan
3	  Buffers: shared hit=1161
4	  ->  Sort  (cost=2458.80..2459.01 rows=85 width=19) (actual time=11.310..11.330 rows=0 loops=1)
5	        Sort Key: dt.tahun_bulan
6	        Sort Method: quicksort  Memory: 25kB
7	        Buffers: shared hit=1161
8	        ->  Hash Join  (cost=2380.01..2456.07 rows=85 width=19) (actual time=11.282..11.302 rows=0 loops=1)
9	              Hash Cond: (dt.tanggal_key = f.tanggal_key)
10	              Buffers: shared hit=1158
11	              ->  Seq Scan on dim_tanggal dt  (cost=0.00..62.88 rows=3288 width=8) (actual time=0.024..0.024 rows=1 loops=1)
12	                    Buffers: shared hit=2
13	              ->  Hash  (cost=2378.95..2378.95 rows=85 width=19) (actual time=11.240..11.258 rows=0 loops=1)
14	                    Buckets: 1024  Batches: 1  Memory Usage: 8kB
15	                    Buffers: shared hit=1156
16	                    ->  Append  (cost=0.00..2378.95 rows=85 width=19) (actual time=11.239..11.257 rows=0 loops=1)
17	                          Buffers: shared hit=1156
18	                          ->  Seq Scan on fakta_penjualan_2020_01 f_1  (cost=0.00..0.00 rows=1 width=22) (actual time=0.003..0.003 rows=0 loops=1)
19	                                Filter: (produk_key = 42)
20	                          ->  Seq Scan on fakta_penjualan_2020_02 f_2  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
21	                                Filter: (produk_key = 42)
22	                          ->  Seq Scan on fakta_penjualan_2020_03 f_3  (cost=0.00..0.00 rows=1 width=22) (actual time=0.002..0.002 rows=0 loops=1)
23	                                Filter: (produk_key = 42)
24	                          ->  Seq Scan on fakta_penjualan_2020_04 f_4  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.001 rows=0 loops=1)
25	                                Filter: (produk_key = 42)
26	                          ->  Seq Scan on fakta_penjualan_2020_05 f_5  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
27	                                Filter: (produk_key = 42)
28	                          ->  Seq Scan on fakta_penjualan_2020_06 f_6  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
29	                                Filter: (produk_key = 42)
30	                          ->  Seq Scan on fakta_penjualan_2020_07 f_7  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.002 rows=0 loops=1)
31	                                Filter: (produk_key = 42)
32	                          ->  Seq Scan on fakta_penjualan_2020_08 f_8  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
33	                                Filter: (produk_key = 42)
34	                          ->  Seq Scan on fakta_penjualan_2020_09 f_9  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.001 rows=0 loops=1)
35	                                Filter: (produk_key = 42)
36	                          ->  Seq Scan on fakta_penjualan_2020_10 f_10  (cost=0.00..0.00 rows=1 width=22) (actual time=0.008..0.009 rows=0 loops=1)
37	                                Filter: (produk_key = 42)
38	                          ->  Seq Scan on fakta_penjualan_2020_11 f_11  (cost=0.00..0.00 rows=1 width=22) (actual time=0.002..0.002 rows=0 loops=1)
39	                                Filter: (produk_key = 42)
40	                          ->  Seq Scan on fakta_penjualan_2020_12 f_12  (cost=0.00..0.00 rows=1 width=22) (actual time=0.002..0.002 rows=0 loops=1)
41	                                Filter: (produk_key = 42)
42	                          ->  Seq Scan on fakta_penjualan_2021_01 f_13  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
43	                                Filter: (produk_key = 42)
44	                          ->  Seq Scan on fakta_penjualan_2021_02 f_14  (cost=0.00..0.00 rows=1 width=22) (actual time=0.014..0.014 rows=0 loops=1)
45	                                Filter: (produk_key = 42)
46	                          ->  Seq Scan on fakta_penjualan_2021_03 f_15  (cost=0.00..0.00 rows=1 width=22) (actual time=0.002..0.002 rows=0 loops=1)
47	                                Filter: (produk_key = 42)
48	                          ->  Seq Scan on fakta_penjualan_2021_04 f_16  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
49	                                Filter: (produk_key = 42)
50	                          ->  Seq Scan on fakta_penjualan_2021_05 f_17  (cost=0.00..0.00 rows=1 width=22) (actual time=0.002..0.002 rows=0 loops=1)
51	                                Filter: (produk_key = 42)
52	                          ->  Seq Scan on fakta_penjualan_2021_06 f_18  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
53	                                Filter: (produk_key = 42)
54	                          ->  Seq Scan on fakta_penjualan_2021_07 f_19  (cost=0.00..0.00 rows=1 width=22) (actual time=0.002..0.002 rows=0 loops=1)
55	                                Filter: (produk_key = 42)
56	                          ->  Seq Scan on fakta_penjualan_2021_08 f_20  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
57	                                Filter: (produk_key = 42)
58	                          ->  Seq Scan on fakta_penjualan_2021_09 f_21  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
59	                                Filter: (produk_key = 42)
60	                          ->  Seq Scan on fakta_penjualan_2021_10 f_22  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.002 rows=0 loops=1)
61	                                Filter: (produk_key = 42)
62	                          ->  Seq Scan on fakta_penjualan_2021_11 f_23  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.001 rows=0 loops=1)
63	                                Filter: (produk_key = 42)
64	                          ->  Seq Scan on fakta_penjualan_2021_12 f_24  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
65	                                Filter: (produk_key = 42)
66	                          ->  Seq Scan on fakta_penjualan_2022_01 f_25  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.001 rows=0 loops=1)
67	                                Filter: (produk_key = 42)
68	                          ->  Seq Scan on fakta_penjualan_2022_02 f_26  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
69	                                Filter: (produk_key = 42)
70	                          ->  Seq Scan on fakta_penjualan_2022_03 f_27  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.001 rows=0 loops=1)
71	                                Filter: (produk_key = 42)
72	                          ->  Seq Scan on fakta_penjualan_2022_04 f_28  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.001 rows=0 loops=1)
73	                                Filter: (produk_key = 42)
74	                          ->  Seq Scan on fakta_penjualan_2022_05 f_29  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
75	                                Filter: (produk_key = 42)
76	                          ->  Seq Scan on fakta_penjualan_2022_06 f_30  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.001 rows=0 loops=1)
77	                                Filter: (produk_key = 42)
78	                          ->  Seq Scan on fakta_penjualan_2022_07 f_31  (cost=0.00..0.00 rows=1 width=22) (actual time=0.002..0.002 rows=0 loops=1)
79	                                Filter: (produk_key = 42)
80	                          ->  Seq Scan on fakta_penjualan_2022_08 f_32  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
81	                                Filter: (produk_key = 42)
82	                          ->  Seq Scan on fakta_penjualan_2022_09 f_33  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.002 rows=0 loops=1)
83	                                Filter: (produk_key = 42)
84	                          ->  Seq Scan on fakta_penjualan_2022_10 f_34  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
85	                                Filter: (produk_key = 42)
86	                          ->  Seq Scan on fakta_penjualan_2022_11 f_35  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.001 rows=0 loops=1)
87	                                Filter: (produk_key = 42)
88	                          ->  Seq Scan on fakta_penjualan_2022_12 f_36  (cost=0.00..0.00 rows=1 width=22) (actual time=0.026..0.026 rows=0 loops=1)
89	                                Filter: (produk_key = 42)
90	                          ->  Seq Scan on fakta_penjualan_2023_01 f_37  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
91	                                Filter: (produk_key = 42)
92	                          ->  Seq Scan on fakta_penjualan_2023_02 f_38  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.001 rows=0 loops=1)
93	                                Filter: (produk_key = 42)
94	                          ->  Seq Scan on fakta_penjualan_2023_03 f_39  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
95	                                Filter: (produk_key = 42)
96	                          ->  Seq Scan on fakta_penjualan_2023_04 f_40  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.001 rows=0 loops=1)
97	                                Filter: (produk_key = 42)
98	                          ->  Seq Scan on fakta_penjualan_2023_05 f_41  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.001 rows=0 loops=1)
99	                                Filter: (produk_key = 42)
100	                          ->  Seq Scan on fakta_penjualan_2023_06 f_42  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
101	                                Filter: (produk_key = 42)
102	                          ->  Seq Scan on fakta_penjualan_2023_07 f_43  (cost=0.00..0.00 rows=1 width=22) (actual time=0.002..0.002 rows=0 loops=1)
103	                                Filter: (produk_key = 42)
104	                          ->  Seq Scan on fakta_penjualan_2023_08 f_44  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.001 rows=0 loops=1)
105	                                Filter: (produk_key = 42)
106	                          ->  Seq Scan on fakta_penjualan_2023_09 f_45  (cost=0.00..0.00 rows=1 width=22) (actual time=0.003..0.003 rows=0 loops=1)
107	                                Filter: (produk_key = 42)
108	                          ->  Seq Scan on fakta_penjualan_2023_10 f_46  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
109	                                Filter: (produk_key = 42)
110	                          ->  Seq Scan on fakta_penjualan_2023_11 f_47  (cost=0.00..0.00 rows=1 width=22) (actual time=0.003..0.003 rows=0 loops=1)
111	                                Filter: (produk_key = 42)
112	                          ->  Seq Scan on fakta_penjualan_2023_12 f_48  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
113	                                Filter: (produk_key = 42)
114	                          ->  Seq Scan on fakta_penjualan_2024_01 f_49  (cost=0.00..102.36 rows=1 width=12) (actual time=0.631..0.631 rows=0 loops=1)
115	                                Filter: (produk_key = 42)
116	                                Rows Removed by Filter: 4189
117	                                Buffers: shared hit=50
118	                          ->  Seq Scan on fakta_penjualan_2024_02 f_50  (cost=0.00..93.01 rows=1 width=12) (actual time=0.517..0.517 rows=0 loops=1)
119	                                Filter: (produk_key = 42)
120	                                Rows Removed by Filter: 3841
121	                                Buffers: shared hit=45
122	                          ->  Seq Scan on fakta_penjualan_2024_03 f_51  (cost=0.00..105.08 rows=1 width=12) (actual time=0.555..0.555 rows=0 loops=1)
123	                                Filter: (produk_key = 42)
124	                                Rows Removed by Filter: 4326
125	                                Buffers: shared hit=51
126	                          ->  Seq Scan on fakta_penjualan_2024_04 f_52  (cost=0.00..90.05 rows=1 width=12) (actual time=0.456..0.456 rows=0 loops=1)
127	                                Filter: (produk_key = 42)
128	                                Rows Removed by Filter: 3684
129	                                Buffers: shared hit=44
130	                          ->  Seq Scan on fakta_penjualan_2024_05 f_53  (cost=0.00..101.08 rows=1 width=12) (actual time=0.540..0.540 rows=0 loops=1)
131	                                Filter: (produk_key = 42)
132	                                Rows Removed by Filter: 4166
133	                                Buffers: shared hit=49
134	                          ->  Seq Scan on fakta_penjualan_2024_06 f_54  (cost=0.00..96.44 rows=1 width=12) (actual time=0.435..0.435 rows=0 loops=1)
135	                                Filter: (produk_key = 42)
136	                                Rows Removed by Filter: 3955
137	                                Buffers: shared hit=47
138	                          ->  Seq Scan on fakta_penjualan_2024_07 f_55  (cost=0.00..107.04 rows=1 width=12) (actual time=0.545..0.545 rows=0 loops=1)
139	                                Filter: (produk_key = 42)
140	                                Rows Removed by Filter: 4403
141	                                Buffers: shared hit=52
142	                          ->  Seq Scan on fakta_penjualan_2024_08 f_56  (cost=0.00..96.94 rows=1 width=12) (actual time=0.435..0.435 rows=0 loops=1)
143	                                Filter: (produk_key = 42)
144	                                Rows Removed by Filter: 3995
145	                                Buffers: shared hit=47
146	                          ->  Seq Scan on fakta_penjualan_2024_09 f_57  (cost=0.00..93.03 rows=1 width=12) (actual time=0.435..0.435 rows=0 loops=1)
147	                                Filter: (produk_key = 42)
148	                                Rows Removed by Filter: 3842
149	                                Buffers: shared hit=45
150	                          ->  Seq Scan on fakta_penjualan_2024_10 f_58  (cost=0.00..102.97 rows=1 width=12) (actual time=0.481..0.481 rows=0 loops=1)
151	                                Filter: (produk_key = 42)
152	                                Rows Removed by Filter: 4238
153	                                Buffers: shared hit=50
154	                          ->  Seq Scan on fakta_penjualan_2024_11 f_59  (cost=0.00..102.68 rows=1 width=12) (actual time=0.464..0.464 rows=0 loops=1)
155	                                Filter: (produk_key = 42)
156	                                Rows Removed by Filter: 4214
157	                                Buffers: shared hit=50
158	                          ->  Seq Scan on fakta_penjualan_2024_12 f_60  (cost=0.00..96.30 rows=1 width=12) (actual time=0.438..0.439 rows=0 loops=1)
159	                                Filter: (produk_key = 42)
160	                                Rows Removed by Filter: 3944
161	                                Buffers: shared hit=47
162	                          ->  Seq Scan on fakta_penjualan_2025_01 f_61  (cost=0.00..101.21 rows=1 width=12) (actual time=0.431..0.431 rows=0 loops=1)
163	                                Filter: (produk_key = 42)
164	                                Rows Removed by Filter: 4177
165	                                Buffers: shared hit=49
166	                          ->  Seq Scan on fakta_penjualan_2025_02 f_62  (cost=0.00..90.74 rows=1 width=12) (actual time=0.430..0.430 rows=0 loops=1)
167	                                Filter: (produk_key = 42)
168	                                Rows Removed by Filter: 3739
169	                                Buffers: shared hit=44
170	                          ->  Seq Scan on fakta_penjualan_2025_03 f_63  (cost=0.00..101.15 rows=1 width=12) (actual time=0.430..0.430 rows=0 loops=1)
171	                                Filter: (produk_key = 42)
172	                                Rows Removed by Filter: 4172
173	                                Buffers: shared hit=49
174	                          ->  Seq Scan on fakta_penjualan_2025_04 f_64  (cost=0.00..103.28 rows=1 width=12) (actual time=0.453..0.453 rows=0 loops=1)
175	                                Filter: (produk_key = 42)
176	                                Rows Removed by Filter: 4262
177	                                Buffers: shared hit=50
178	                          ->  Seq Scan on fakta_penjualan_2025_05 f_65  (cost=0.00..102.36 rows=1 width=12) (actual time=0.420..0.420 rows=0 loops=1)
179	                                Filter: (produk_key = 42)
180	                                Rows Removed by Filter: 4189
181	                                Buffers: shared hit=50
182	                          ->  Seq Scan on fakta_penjualan_2025_06 f_66  (cost=0.00..95.16 rows=1 width=12) (actual time=0.393..0.394 rows=0 loops=1)
183	                                Filter: (produk_key = 42)
184	                                Rows Removed by Filter: 3933
185	                                Buffers: shared hit=46
186	                          ->  Seq Scan on fakta_penjualan_2025_07 f_67  (cost=0.00..103.11 rows=1 width=12) (actual time=0.408..0.408 rows=0 loops=1)
187	                                Filter: (produk_key = 42)
188	                                Rows Removed by Filter: 4249
189	                                Buffers: shared hit=50
190	                          ->  Seq Scan on fakta_penjualan_2025_08 f_68  (cost=0.00..101.14 rows=1 width=12) (actual time=0.402..0.402 rows=0 loops=1)
191	                                Filter: (produk_key = 42)
192	                                Rows Removed by Filter: 4171
193	                                Buffers: shared hit=49
194	                          ->  Seq Scan on fakta_penjualan_2025_09 f_69  (cost=0.00..96.54 rows=1 width=12) (actual time=0.431..0.431 rows=0 loops=1)
195	                                Filter: (produk_key = 42)
196	                                Rows Removed by Filter: 3963
197	                                Buffers: shared hit=47
198	                          ->  Seq Scan on fakta_penjualan_2025_10 f_70  (cost=0.00..100.40 rows=1 width=12) (actual time=0.415..0.415 rows=0 loops=1)
199	                                Filter: (produk_key = 42)
200	                                Rows Removed by Filter: 4112
201	                                Buffers: shared hit=49
202	                          ->  Seq Scan on fakta_penjualan_2025_11 f_71  (cost=0.00..102.36 rows=1 width=12) (actual time=0.443..0.443 rows=0 loops=1)
203	                                Filter: (produk_key = 42)
204	                                Rows Removed by Filter: 4189
205	                                Buffers: shared hit=50
206	                          ->  Seq Scan on fakta_penjualan_2025_12 f_72  (cost=0.00..94.11 rows=1 width=12) (actual time=0.408..0.408 rows=0 loops=1)
207	                                Filter: (produk_key = 42)
208	                                Rows Removed by Filter: 3849
209	                                Buffers: shared hit=46
210	                          ->  Seq Scan on fakta_penjualan_2026_01 f_73  (cost=0.00..0.00 rows=1 width=22) (actual time=0.002..0.002 rows=0 loops=1)
211	                                Filter: (produk_key = 42)
212	                          ->  Seq Scan on fakta_penjualan_2026_02 f_74  (cost=0.00..0.00 rows=1 width=22) (actual time=0.011..0.011 rows=0 loops=1)
213	                                Filter: (produk_key = 42)
214	                          ->  Seq Scan on fakta_penjualan_2026_03 f_75  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.002 rows=0 loops=1)
215	                                Filter: (produk_key = 42)
216	                          ->  Seq Scan on fakta_penjualan_2026_04 f_76  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
217	                                Filter: (produk_key = 42)
218	                          ->  Seq Scan on fakta_penjualan_2026_05 f_77  (cost=0.00..0.00 rows=1 width=22) (actual time=0.002..0.002 rows=0 loops=1)
219	                                Filter: (produk_key = 42)
220	                          ->  Seq Scan on fakta_penjualan_2026_06 f_78  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
221	                                Filter: (produk_key = 42)
222	                          ->  Seq Scan on fakta_penjualan_2026_07 f_79  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
223	                                Filter: (produk_key = 42)
224	                          ->  Seq Scan on fakta_penjualan_2026_08 f_80  (cost=0.00..0.00 rows=1 width=22) (actual time=0.004..0.004 rows=0 loops=1)
225	                                Filter: (produk_key = 42)
226	                          ->  Seq Scan on fakta_penjualan_2026_09 f_81  (cost=0.00..0.00 rows=1 width=22) (actual time=0.002..0.002 rows=0 loops=1)
227	                                Filter: (produk_key = 42)
228	                          ->  Seq Scan on fakta_penjualan_2026_10 f_82  (cost=0.00..0.00 rows=1 width=22) (actual time=0.005..0.005 rows=0 loops=1)
229	                                Filter: (produk_key = 42)
230	                          ->  Seq Scan on fakta_penjualan_2026_11 f_83  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.001 rows=0 loops=1)
231	                                Filter: (produk_key = 42)
232	                          ->  Seq Scan on fakta_penjualan_2026_12 f_84  (cost=0.00..0.00 rows=1 width=22) (actual time=0.015..0.015 rows=0 loops=1)
233	                                Filter: (produk_key = 42)
234	                          ->  Seq Scan on fakta_penjualan_lain f_85  (cost=0.00..0.00 rows=1 width=22) (actual time=0.001..0.002 rows=0 loops=1)
235	                                Filter: (produk_key = 42)
236	Planning:
237	  Buffers: shared hit=2421
238	Planning Time: 8.204 ms
239	Execution Time: 12.388 ms
239 baris

Kueri berhasil dijalankan.
localhost:5444 (PostgreSQL)
nusamart_dw
pemilik
**Selisih & penjelasan:** `<isi — bila perencana memilih seq scan walau indeks ada, itu pilihan yang benar bila selectivity nyata lebih rendah dari perkiraan; bandingkan rows aktual vs estimasi pada simpul fakta>`

## Analisis

1. **Partisi hanya membeli sesuatu bila predikat menyentuh kunci partisi.** Pola 1 dan 3 memakai `tanggal_key`; pola 1 menuai pruning, pola 3 tidak karena rentangnya menutupi seluruh data. Pola 2 dan 4 tidak menyentuh `tanggal_key` → partisi tidak memangkas, hanya menambah simpul.
2. **Indeks membeli sesuatu bila selectivity tinggi.** Pola 2 (1 baris) jelas menang. Pola 4 (0,33%) menang di halaman tapi bisa kalah di waktu. Pola 1 (4,2%) dan pola 3 (100%) tidak menang.
3. **Aggregate table membeli sesuatu bila grain query cocok dengan grain agregat.** Pola 3 cocok persis. Pola 1 cocok bila laporannya per kategori × provinsi × bulan. Pola 2 dan 4 tidak.
4. **Prediksi yang salah adalah hasil yang sah.** Bila pola 4 ternyata memilih seq scan, itu bukan kegagalan — itu bukti bahwa selectivity nyata berbeda dari perkiraan, dan justru itulah yang dicari modul ini.
5. **Total halaman bisa menyesatkan.** Pada pola 1, subtree fakta turun dari 112.768 ke 2.400 halaman, tetapi total simpul teratas hampir tidak berubah karena `dim_produk` di-scan sekali per baris fakta. Membaca halaman per simpul memisahkan efek tindakan dari efek join.

## Kesimpulan

Tidak ada satu tindakan optimisasi yang benar untuk semua pola. Partisi menjawab filter rentang tanggal (pola 1), indeks menjawab point lookup dan filter selektif (pola 2, pola 4), aggregate table menjawab pertanyaan yang menutupi hampir seluruh tabel (pola 3), dan sebagian pola — pencarian nomor struk bila kolomnya tidak ada di fakta — memang tidak perlu tindakan apa pun pada gudang. Prediksi yang meleset diajukan sebagai temuan, bukan disembunyikan: selisih antara prediksi dan hasil menunjukkan bahwa perencana bekerja atas selectivity nyata, bukan atas niat penulis query.

## Lampiran

- `latihan-6.1.md` (berkas ini)
- Keluaran `EXPLAIN (ANALYZE, BUFFERS)` mentah untuk keempat pola — simpan sebagai `latihan-6.1-explain.txt`
- `pre-lab.md`, `baseline.md`, `catatan-optimisasi.md` sebagai rujukan angka
- `q-baseline.sql`, `q-pruning.sql` sebagai pembanding

### Checklist pengumpulan

- Tabel ringkas prediksi diisi sebelum menjalankan query
- Empat blok "hasil aktual" diisi dengan angka eksekusi 1 dan 3
- Empat blok "selisih & penjelasan" menyebut **halaman**, bukan hanya detik
- Setiap klaim menyebut kondisi uji (dataset sedang, eksekusi ke berapa, `ANALYZE` sudah dijalankan)
- Bila ada prediksi yang meleset, disebutkan apa yang membuatnya meleset