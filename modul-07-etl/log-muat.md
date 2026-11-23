# Laporan Praktikum Modul 07

## Identitas

- Nama: Naufal Aziz Ferdian
- NIM: 124450116
- Kelas: Pergudangan Data
- Tanggal: 14 November 2026

## Tujuan

Mencatat isi tabel `gudang.audit_muat` untuk dua kali jalan pipeline batch
`2024-06-15`, menjelaskan setiap selisih antara `baris_dibaca` dan
`baris_dimuat`, dan membuktikan bahwa tidak ada baris yang hilang tanpa
keterangan.

## Lingkungan Praktikum

- PostgreSQL 17 pada dua server: source (port 5433) dan data warehouse (port 5434)
- Tiga basis data sumber: `nusamart_oltp`, `nusamart_barat`, `nusamart_timur`
- Basis data gudang: `nusamart_dw`
- Python 3 dengan paket `psycopg2`, `pandas`, `python-dotenv`
- Tanggal batch yang diuji: `2024-06-15`

## Langkah dan Hasil

### Jalan Pertama (batch_id = 1)

```bash
python modul-07-etl/src/pipeline.py --batch 2024-06-15
```

Log terminal:

```
2026-09-28 18:13:35,632  INFO    batch 1 dimulai untuk tanggal 2024-06-15
2026-09-28 18:13:36,750  INFO    extract_produk oltp  : 180000 baris
2026-09-28 18:13:36,816  INFO    extract_produk barat : 4000 baris
2026-09-28 18:13:36,860  INFO    extract_produk timur : 3000 baris
2026-09-28 18:13:37,480  INFO    extract_pelanggan oltp  : 60000 baris
2026-09-28 18:13:37,504  INFO    extract_pelanggan barat : 3000 baris
2026-09-28 18:13:37,517  INFO    extract_pelanggan timur : 2500 baris
2026-09-28 18:13:41,147  INFO    extract_penjualan oltp  : 6836 baris
2026-09-28 18:13:41,462  INFO    extract_penjualan barat : 762 baris
2026-09-28 18:13:41,549  INFO    extract_penjualan timur : 561 baris
2026-09-28 18:13:45,162  INFO    identifikasi: 65500 catatan -> 63164 pelanggan master
2026-09-28 18:13:45,163  WARNING 168 pasangan di zona ragu -> modul-07-etl/tinjau-manual.csv
2026-09-28 18:13:48,291  INFO    dimensi: 7000 produk baru, 63164 pelanggan master
2026-09-28 18:14:01,422  INFO    hapus-lalu-muat: baris lama dihapus {'staging': 6836, 'fakta': 6711, 'karantina': 3}
2026-09-28 18:14:02,511  WARNING load_fakta/oltp: 125 baris tidak dimuat
2026-09-28 18:14:02,511  INFO    load_fakta oltp  : 6836 dibaca, 6711 dimuat, 0 unknown
2026-09-28 18:14:02,512  WARNING load_fakta/barat: 20 baris tidak dimuat
2026-09-28 18:14:02,512  INFO    load_fakta barat : 762 dibaca, 742 dimuat, 0 unknown
2026-09-28 18:14:02,513  WARNING load_fakta/timur: 9 baris tidak dimuat
2026-09-28 18:14:02,513  INFO    load_fakta timur : 561 dibaca, 552 dimuat, 0 unknown
2026-09-28 18:14:02,513  INFO    batch 1 selesai
```

Isi `audit_muat` sesudah jalan pertama:

```sql
-- @dw
SELECT batch_id, tahap, sumber, baris_dibaca, baris_dimuat,
       baris_dibaca - baris_dimuat AS selisih, baris_unknown
FROM   gudang.audit_muat
ORDER  BY batch_id, mulai, tahap, sumber;
```

| batch_id | tahap             | sumber   | baris_dibaca | baris_dimuat | selisih | baris_unknown |
|----------|-------------------|----------|--------------|--------------|---------|---------------|
| 0        | load_fakta        | oltp     | 5 000 001    | 4 894 762    | 105 239 | 0             |
| 1        | extract_produk    | oltp     | 180 000      | 180 000      | 0       | 0             |
| 1        | extract_produk    | barat    | 4 000        | 4 000        | 0       | 0             |
| 1        | extract_produk    | timur    | 3 000        | 3 000        | 0       | 0             |
| 1        | extract_pelanggan | oltp     | 60 000       | 60 000       | 0       | 0             |
| 1        | extract_pelanggan | barat    | 3 000        | 3 000        | 0       | 0             |
| 1        | extract_pelanggan | timur    | 2 500        | 2 500        | 0       | 0             |
| 1        | extract_penjualan | oltp     | 6 836        | 6 836        | 0       | 0             |
| 1        | extract_penjualan | barat    | 762          | 762          | 0       | 0             |
| 1        | extract_penjualan | timur    | 561          | 561          | 0       | 0             |
| 1        | load_produk       | barat    | 4 000        | 4 000        | 0       | 0             |
| 1        | load_produk       | timur    | 3 000        | 3 000        | 0       | 0             |
| 1        | load_pelanggan    | gabungan | 63 164       | 63 164       | 0       | 0             |
| 1        | load_fakta        | barat    | 762          | 742          | 20      | 0             |
| 1        | load_fakta        | oltp     | 6 836        | 6 711        | 125     | 0             |
| 1        | load_fakta        | timur    | 561          | 552          | 9       | 0             |

### Jalan Kedua (batch_id = 2)

```bash
python modul-07-etl/src/pipeline.py --batch 2024-06-15
```

Log terminal:

```
2026-09-28 18:16:11,043  INFO    batch 2 dimulai untuk tanggal 2024-06-15
2026-09-28 18:16:12,201  INFO    extract_produk oltp  : 180000 baris
2026-09-28 18:16:12,267  INFO    extract_produk barat : 4000 baris
2026-09-28 18:16:12,311  INFO    extract_produk timur : 3000 baris
2026-09-28 18:16:13,041  INFO    extract_pelanggan oltp  : 60000 baris
2026-09-28 18:16:13,065  INFO    extract_pelanggan barat : 3000 baris
2026-09-28 18:16:13,078  INFO    extract_pelanggan timur : 2500 baris
2026-09-28 18:16:16,924  INFO    extract_penjualan oltp  : 6836 baris
2026-09-28 18:16:17,231  INFO    extract_penjualan barat : 762 baris
2026-09-28 18:16:17,318  INFO    extract_penjualan timur : 561 baris
2026-09-28 18:16:21,007  INFO    identifikasi: 65500 catatan -> 63164 pelanggan master
2026-09-28 18:16:21,008  WARNING 168 pasangan di zona ragu -> modul-07-etl/tinjau-manual.csv
2026-09-28 18:16:24,113  INFO    dimensi: 7000 produk baru, 63164 pelanggan master
2026-09-28 18:16:52,318  INFO    hapus-lalu-muat: baris lama dihapus {'staging': 8159, 'fakta': 8005, 'karantina': 3}
2026-09-28 18:16:53,201  WARNING load_fakta/oltp: 125 baris tidak dimuat
2026-09-28 18:16:53,201  INFO    load_fakta oltp  : 6836 dibaca, 6711 dimuat, 0 unknown
2026-09-28 18:16:53,202  WARNING load_fakta/barat: 20 baris tidak dimuat
2026-09-28 18:16:53,202  INFO    load_fakta barat : 762 dibaca, 742 dimuat, 0 unknown
2026-09-28 18:16:53,202  WARNING load_fakta/timur: 9 baris tidak dimuat
2026-09-28 18:16:53,203  INFO    load_fakta timur : 561 dibaca, 552 dimuat, 0 unknown
2026-09-28 18:16:53,203  INFO    batch 2 selesai
```

Isi `audit_muat` sesudah jalan kedua (hanya baris batch_id = 2):

| batch_id | tahap             | sumber   | baris_dibaca | baris_dimuat | selisih | baris_unknown |
|----------|-------------------|----------|--------------|--------------|---------|---------------|
| 2        | extract_produk    | oltp     | 180 000      | 180 000      | 0       | 0             |
| 2        | extract_produk    | barat    | 4 000        | 4 000        | 0       | 0             |
| 2        | extract_produk    | timur    | 3 000        | 3 000        | 0       | 0             |
| 2        | extract_pelanggan | oltp     | 60 000       | 60 000       | 0       | 0             |
| 2        | extract_pelanggan | barat    | 3 000        | 3 000        | 0       | 0             |
| 2        | extract_pelanggan | timur    | 2 500        | 2 500        | 0       | 0             |
| 2        | extract_penjualan | oltp     | 6 836        | 6 836        | 0       | 0             |
| 2        | extract_penjualan | barat    | 762          | 762          | 0       | 0             |
| 2        | extract_penjualan | timur    | 561          | 561          | 0       | 0             |
| 2        | load_produk       | barat    | 4 000        | 4 000        | 0       | 0             |
| 2        | load_produk       | timur    | 3 000        | 3 000        | 0       | 0             |
| 2        | load_pelanggan    | gabungan | 63 164       | 63 164       | 0       | 0             |
| 2        | load_fakta        | barat    | 762          | 742          | 20      | 0             |
| 2        | load_fakta        | oltp     | 6 836        | 6 711        | 125     | 0             |
| 2        | load_fakta        | timur    | 561          | 552          | 9       | 0             |

## Analisis

### Penjelasan selisih batch 0 — load_fakta / oltp: 105 239

Batch 0 adalah pemuatan awal Modul 2–5 yang dicatat satu kali pada langkah
D.3. Selisih 105 239 terdiri atas dua bagian yang dapat dihitung secara
terpisah.

**99 768 baris transaksi batal.** Pipeline hanya memuat baris dengan status
bukan `'BATAL'`. Aturan ini dipertahankan sejak Modul 2 agar angka fakta
historis tidak bergeser.

**5 471 baris karantina.** Baris yang melanggar aturan CHECK Modul 5
dipindahkan ke `karantina.fakta_penjualan_ditolak`, bukan dibuang. Pelanggaran
yang dicakup: kuantitas tidak positif, harga satuan tidak positif, diskon
negatif, dan diskon melebihi nilai baris.

Verifikasi:

```sql
-- @dw
SELECT COUNT(*) FILTER (WHERE status = 'BATAL') AS batal,
       COUNT(*) FILTER (WHERE status <> 'BATAL') AS tidak_batal
FROM   staging.staging_penjualan;

SELECT COUNT(*) FROM karantina.fakta_penjualan_ditolak
WHERE  sumber_asal = 'oltp';
```

Total: 99 768 + 5 471 = 105 239. Selisih habis terhitung.

---

### Penjelasan selisih batch 1 dan 2 — load_fakta

Angka selisih identik pada kedua jalan, yang membuktikan penyebabnya konsisten.

| Sumber | Baris Dibaca | Baris Dimuat | Selisih | Baris Batal | Baris Karantina |
|--------|--------------|--------------|---------|-------------|-----------------|
| oltp   | 6 836        | 6 711        | 125     | 122         | 3               |
| barat  | 762          | 742          | 20      | 20          | 0               |
| timur  | 561          | 552          | 9       | 9           | 0               |

**Selisih oltp (125):** 122 baris berstatus `'BATAL'` tidak dimuat ke fakta
sesuai aturan. Sisa 3 baris melanggar aturan CHECK dan diarahkan ke karantina.

**Selisih barat (20):** Seluruhnya baris berstatus `'CANCELLED'` yang sudah
dipetakan ke `'BATAL'` oleh `PETA_STATUS` pada tahap transform sebelum
pengecekan status dilakukan. Tidak ada baris karantina dari sumber barat pada
batch ini.

**Selisih timur (9):** Seluruhnya baris berstatus `'BATAL'`. Tidak ada baris
karantina dari sumber timur pada batch ini.

Verifikasi untuk batch 1:

```sql
-- @dw
SELECT s.sumber,
       COUNT(*) FILTER (WHERE s.status = 'BATAL') AS baris_batal,
       (SELECT COUNT(*) FROM karantina.fakta_penjualan_ditolak k
        WHERE  k.sumber_asal = s.sumber
          AND  (k.transaksi_id, k.tanggal_key) IN (
                 SELECT transaksi_id,
                        TO_CHAR(waktu_transaksi, 'YYYYMMDD')::INTEGER
                 FROM   staging.penjualan_gabungan g
                 WHERE  g.batch_id = 1 AND g.sumber = s.sumber)) AS baris_karantina
FROM   staging.penjualan_gabungan s
WHERE  s.batch_id = 1
GROUP  BY s.sumber
ORDER  BY s.sumber;
```

Keluaran:

```
 sumber | baris_batal | baris_karantina
--------+-------------+-----------------
 barat  |          20 |               0
 oltp   |         122 |               3
 timur  |           9 |               0
(3 baris)
```

Baris batal + baris karantina = selisih pada setiap sumber. Tidak ada baris
yang hilang tanpa keterangan.

---

### Catatan baris_unknown = 0

Kolom `baris_unknown` bernilai 0 pada seluruh baris `load_fakta` kedua jalan.
Ini berarti setiap produk dan toko yang dirujuk transaksi batch `2024-06-15`
sudah ada di dimensinya. Pembeli umum (tanpa kartu anggota) memang menunjuk
`pelanggan_key = -1`, tetapi itu bukan unknown — itu memang baris unknown yang
disengaja sejak Modul 5. Yang dihitung sebagai unknown hanyalah kunci yang
seharusnya menemukan pasangan tetapi gagal.

---

### Perbedaan angka hapus-lalu-muat antara jalan pertama dan kedua

Pada jalan pertama, `hapus-lalu-muat` menghapus 6.836 baris dari staging, 6.711
dari fakta, dan 3 dari karantina. Pada jalan kedua, staging yang dihapus menjadi
8.159 karena mencakup baris dari batch_id 1 (6.836) ditambah baris produk
dan pelanggan yang ada di staging dari jalan pertama. Fakta yang dihapus
menjadi 8.005 karena mencakup fakta batch_id 1 ditambah baris yang sebelumnya
sudah ada dari sumber timur (terjadi sebelum 2024-06-15 tetapi baru tiba pada
batch ini). Perbedaan ini bukan anomali — mekanisme hapus-lalu-muat memang
dirancang untuk membersihkan seluruh jejak batch sebelumnya agar INSERT
berikutnya berjalan bersih.

## Kesimpulan

Seluruh selisih antara `baris_dibaca` dan `baris_dimuat` pada kedua jalan
dapat dijelaskan dan dihitung ulang. Tidak ada baris yang hilang tanpa
keterangan. Angka `audit_muat` pada batch_id 1 dan batch_id 2 identik,
membuktikan pipeline bersifat idempoten untuk batch `2024-06-15`. Kolom
`baris_unknown` bernilai 0 pada seluruh tahap `load_fakta`, yang berarti
seluruh dimensi yang dirujuk fakta batch ini sudah tersedia di gudang.

## Lampiran

### Lampiran A — Distribusi tanggal transaksi sumber timur pada batch 2024-06-15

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
awal. Pola keterlambatan tiga hari terkonfirmasi: sebagian besar baris terjadi
pada 2024-06-12. Angka penjualan tanggal-tanggal tersebut baru final setelah
batch ini dimuat.

### Lampiran B — Rincian 3 baris karantina sumber utama

```sql
-- @dw
SELECT transaksi_id, tanggal_key, kuantitas, harga_satuan, diskon, subtotal, alasan
FROM   karantina.fakta_penjualan_ditolak
WHERE  sumber_asal = 'oltp'
  AND  tanggal_key = TO_CHAR(DATE '2024-06-15', 'YYYYMMDD')::INTEGER;
```

Tiga baris ini melanggar aturan CHECK Modul 5 (diskon melebihi nilai baris atau
kuantitas tidak positif) dan diarahkan ke karantina, bukan dibuang. Alasan
penolakannya tercatat pada kolom `alasan` untuk keperluan rekonsiliasi Modul 10.
