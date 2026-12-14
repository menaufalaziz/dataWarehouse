# Aturan Kualitas — Modul 10

Aturan dibagi tiga lapis:

1. **Uji dbt** — berjalan otomatis setiap `dbt build`/`dbt test`.
2. **Uji singular** — query SQL yang mengembalikan baris yang melanggar; lulus bila tidak mengembalikan baris.
3. **Aturan bisnis dengan karantina** — transaksi yang melanggar dipindahkan ke `gudang.karantina_penjualan`, dihapus dari fakta, tetapi tidak dihapus dari sumber atau staging.

## 1. Kebijakan severity

| Severity | Arti | Dipakai untuk |
|---|---|---|
| `error` | build berhenti; hasil tidak boleh dipakai | kunci rusak, relasi putus, aritmetika salah |
| `warn` | build lanjut, pelanggaran dicatat | kondisi yang benar secara data tetapi berdampak pada waktu/interpretasi |

Pemilihan ini sengaja: 145 baris terlambat tetap **benar** dan harus tetap masuk ke tanggal kejadiannya, sehingga `keterlambatan_batch` berstatus `warn`. Sebaliknya, 39 subtotal yang salah mengubah angka penjualan, sehingga `subtotal_konsisten` berstatus `error`.

## 2. Uji generic pada `schema.yml`

| Model / kolom | Uji | Severity | Dimensi | Alasan |
|---|---|---|---|---|
| `dim_produk.produk_key` | `unique`, `not_null` | error | uniqueness, completeness | Surrogate key harus unik; satu produk boleh punya banyak versi, jadi uji `unique` **tidak** dipasang pada `produk_id` |
| `dim_produk.produk_id` | `not_null` | error | completeness | Natural key tetap wajib ada |
| `dim_audit.audit_key` | `unique`, `not_null` | error | uniqueness | Tanpa kunci unik, pemuatan ulang selektif tidak mungkin |
| `dim_audit.status_mutu` | `accepted_values` | warn | validity |Nilai baru perlu diketahui, tetapi tidak merusak angka |
| `dim_toko.toko_key` | `unique`, `not_null` | error | uniqueness | Satu baris per toko |
| `stg_penjualan.transaksi_id` | `not_null` | error | completeness | Baris tanpa id tidak dapat ditelusuri |
| `stg_penjualan.tanggal_transaksi` | `not_null` | error | completeness | Tanggal dipakai untuk join SCD dan `tanggal_key` |
| `stg_toko.toko_id` | `unique`, `not_null` | error | uniqueness | Mencegah duplikasi toko sebelum masuk dimensi |
| `fct_penjualan.transaksi_id` | `not_null` | error | completeness | Harus dapat ditelusuri ke sumber |
| `fct_penjualan.produk_key`, `.toko_key`, `.audit_key` | `not_null` + `relationships` | error | integrity | Unknown diberi kunci `-1`, bukan `NULL`, tetapi tetap harus menunjuk ke baris dimensi |
| `fct_penjualan.sistem_asal` | `accepted_values` (`oltp`, `barat`, `timur`) | warn | validity | Sumber keempat perlu dipetakan, bukan ditolak |

Jumlah uji generic: 20. Bersama 4 uji singular, total **24 data test**.

## 3. Uji singular di `modul-08-dbt/tests/`

| Uji | Severity | Dimensi | Query mengembalikan |
|---|---|---|---|
| `satu_versi_scd_aktif.sql` | error | uniqueness | Produk yang memiliki lebih dari satu baris `baris_kini` |
| `subtotal_konsisten.sql` | error | consistency | Baris fakta dengan `subtotal <> ROUND(kuantitas*harga-diskon, 2)` |
| `keterlambatan_batch.sql` | warn | timeliness | Transaksi dengan selisih >3 hari terhadap tanggal maksimum batchnya; batch 0 dikecualikan |
| `total_penjualan_konsisten.sql` | error | consistency | Selisih antara `SUM(subtotal)` fakta dan `SUM(nilai_penjualan)` agregat bulanan |

`agg_penjualan_bulanan.sql` ditambahkan sebagai model ke-8 supaya uji terakhir memiliki lawan banding yang nyata, bukan query yang selalu benar.

## 4. Aturan bisnis dengan karantina

### `subtotal_konsisten`

```text
subtotal = ROUND(kuantitas × harga_satuan − diskon, 2)
```

- Implementasi: `ddl-karantina.sql` (struktur) dan `karantina-subtotal.sql` (penegakan).
- Satu transaksi dikarantina satu kali, dengan `baris_asli` berisi **seluruh** baris struknya dalam `JSONB`.
- Indeks unik `(batch_id, aturan, sumber, transaksi_id)` membuat skrip idempoten.
- Transaksi terkarantina dihapus dari `gudang.fakta_penjualan` dan disaring di `fct_penjualan` dbt memakai `NOT EXISTS`.
- Data di `nusamart` dan `staging.penjualan_gabungan` **tidak disentuh**.

Hasil: 101 transaksi dikarantina (61 di batch 0, 1 di batch 1, 39 di batch 3), meliputi 335 baris struk.

### Aturan yang direkomendasikan belum diterapkan

| Aturan | Dimensi | Severity | Alasan belum diterapkan |
|---|---|---|---|
| `harga_wajar_per_produk` — harga >10× median produk | accuracy | error | Perlu ambang yang disepakati pemilik data; dampaknya Rp1,21 M |
| `nomor_struk_unik_per_toko` — satu struk hanya satu `transaksi_id` | uniqueness | error | Perlu keputusan mana yang salinan (id +500.000) |
| `toko_aktif_mengirim` — setiap toko aktif mengirim minimal satu struk | completeness | warn | Tidak bisa diperbaiki di gudang; memerlukan SLA sumber |
| `batas_keterlambatan` — sudah ada sebagai uji dbt | timeliness | warn | Sudah berjalan |

## 5. Aturan rekonsiliasi

Empat besaran harus dibandingkan antara sumber dan gudang: jumlah baris, transaksi unik, total kuantitas, dan total nilai (`02-reconciliation.sql`). Selisih boleh tidak nol, tetapi **jumlah penjelasan harus sama persis dengan selisihnya**.

Untuk batch `2026-01-15`:

| Besaran | Sumber | Gudang | Selisih |
|---|---:|---:|---:|
| baris | 3.950 | 3.911 | 39 |
| transaksi unik | 3.950 | 3.911 | 39 |
| kuantitas | 3.950,00 | 3.911,00 | 39,00 |
| nilai | 1.549.604.924,41 | 1.545.395.390,77 | 4.209.533,64 |

Penjelasan: 39 baris terkarantina; 0 transaksi batal; 0 baris belum masuk staging; 0 baris staging yang tidak masuk fakta. 39 = 39, dan nilainya `4.209.533,64` sama persis dengan nilai karantina batch 3.

## 6. Hasil eksekusi

| Tahap | Perintah | Hasil |
|---|---|---|
| Sebelum karantina (mart masih mengambil keadaan lama) | `dbt test --store-failures` | PASS 22, WARN 1 (145), ERROR 1 (62) |
| Sesudah karantina | `dbt build` | PASS 31, WARN 1, ERROR 0 dari 32 node |
| Sesudah karantina | `dbt test --store-failures --no-partial-parse` | PASS 23, WARN 1, ERROR 0 dari 24 test |

Baris gagal uji keterlambatan dapat diperiksa di `dbt_dbt_test__audit.keterlambatan_batch`. Log lengkap ada di `hasil-uji-sebelum-karantina.txt`, `hasil-dbt-build-setelah-karantina.txt`, dan `hasil-uji-sesudah-karantina.txt`.
