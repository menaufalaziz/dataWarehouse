# Jawaban Analisis — Modul 10

## 1. Apa bedanya profiling Modul 1 dan profiling Modul 10?

Modul 1 memprofile untuk **memahami** sumber: bentuk kolom, rentang nilai, kardinalitas, dan pola umum. Modul 10 memprofile untuk **menemukan yang tidak diharapkan**, dengan membandingkan batch terhadap batch sebelumnya. Pemeriksaan SQL-nya hampir sama; yang berubah adalah pembandingnya. Karena ada profil historis, nilai yang masih "masuk akal" secara absolut—misalnya harga `86.349.410,00`—tetap terdeteksi sebagai anomali ketika 1000× dari kebiasaan produknya.

## 2. Mengapa analisis antar-batch penting?

Beberapa cacat hanya terlihat sebagai **perubahan tanpa sebab**:

| Metrik | Batch 0 | Batch 3 | Penafsiran |
|---|---:|---:|---|
| Rata-rata harga | 160.946,61 | 392.091,90 | 14 baris harga 1.000× mendongkrak rata-rata |
| Rata-rata kuantitas | 2,001 | 1,000 | Pola transaksi berubah; perlu ditanyakan ke sumber |
| Toko mengirim | 240 | 39 | 201 toko tidak mengirim sama sekali |

Pemeriksaan within-batch saja akan menyimpulkan semua nilai di atas "valid", karena tidak ada constraint yang melarangnya.

## 3. Mengapa 24 uji dbt masih belum cukup?

Uji dbt memeriksa **baris yang ada**. Tiga masalah penting luput:

- 201 toko absen tidak menghasilkan baris, jadi tidak ada yang diuji.
- 14 harga 1.000× tetap positif dan subtotalnya konsisten, sehingga lolos `subtotal_konsisten`.
- 47 struk ganda memiliki `transaksi_id` berbeda, sehingga uji `unique` pada kunci tidak menemukan apa-apa.

Itulah sebabnya modul tetap meminta profiling manual dan rekonsiliasi sumber lawan gudang, bukan hanya menambah lebih banyak test.

## 4. Mengapa data sumber tidak diubah langsung?

Karena sumber adalah catatan sistem operasional. Menghapus atau memperbaiki transaksi di sana akan menghilangkan bukti apa yang sebenarnya dikirim POS, dan rekonsiliasi berikutnya kehilangan dasar. Batch memang **ditambahkan** ke sumber pada pre-lab, tetapi itu adalah pemuatan data baru, bukan perubahan data lama. Baris lama tetap 34.986 dan 100.000 dengan hash yang tercatat di `bukti-sumber-tidak-berubah.md`.

## 5. Mengapa karantina, bukan sekadar `DELETE`?

`DELETE` membuat angka bersih tetapi kehilangan jejak. Karantina menyimpan:

- `batch_id` dan `aturan` yang dilanggar;
- `alasan` berupa ringkasan hitungan;
- `ditemukan` dan `ditinjau` untuk alur review;
- `baris_asli` berupa `JSONB` berisi **seluruh** baris struk, termasuk baris yang subtotalnya benar.

Dengan begitu, transaksi dapat dipulihkan atau diperbaiki tanpa kembali ke berkas CSV. Rekonsiliasi juga tetap bisa menjelaskan selisih 39 baris dan `4.209.533,64`.

## 6. Mengapa indeks unik pada tabel karantina penting?

Indeks `(batch_id, aturan, sumber, transaksi_id)` membuat `karantina-subtotal.sql` **idempoten**. Skrip dijalankan tiga kali dan setiap kali menghasilkan 101 transaksi/335 baris struk, bukan 202 atau 303. Tanpa indeks ini, setiap retry akan menggandakan karantina dan fakta menjadi semakin berkurang.

## 7. Mengapa `keterlambatan_batch` berstatus `warn`, sedangkan `subtotal_konsisten` `error`?

Severity mengikuti konsekuensi terhadap kebenaran angka:

- 145 baris terlambat **benar** dan terjadi pada tanggalnya sendiri. Yang berubah hanyalah kapan angka menjadi stabil. Menolaknya akan menghilangkan penjualan yang nyata.
- 39 subtotal salah **mengubah nilai** penjualan. Jika dibiarkan, setiap laporan dan dashboard mewarisi kesalahan itu.

Karena itu yang pertama `warn`, yang kedua `error`.

## 8. Mengapa uji `unique` dipasang pada `produk_key`, bukan `produk_id`?

`dim_produk` adalah SCD Type 2: satu `produk_id` memang boleh memiliki beberapa versi. Yang harus unik adalah surrogate key `produk_key`. Memasang `unique` pada `produk_id` akan menggagalkan seluruh build setiap kali harga atau kategori produk berubah. Uji `satu_versi_scd_aktif` menjaga agar meskipun banyak versi ada, hanya satu yang berlaku saat ini—jika tidak, join fakta akan menggandakan baris.

## 9. Mengapa model `agg_penjualan_bulanan` ditambahkan?

Supaya uji `total_penjualan_konsisten` memiliki lawan banding yang nyata. Tanpa agregat itu, uji akan membandingkan fakta dengan dirinya sendiri dan selalu lulus. Sesudah karantina dan build ulang, total keduanya sama dan selisihnya `0,00`.

## 10. Mengapa rekonsiliasi memakai empat besaran?

Karena masing-masing buta terhadap yang lain:

| Besaran | Yang terdeteksi |
|---|---|
| Jumlah baris | Baris hilang atau kembar saat pemuatan |
| Transaksi unik | Baris kembar yang **menggantikan**, bukan menambah |
| Total kuantitas | Kesalahan measure tanpa perubahan jumlah baris |
| Total nilai | Konversi satuan atau pembulatan |

Dalam batch ini keempatnya bergerak searah (+39 baris, +39 transaksi, +39 kuantitas, +`4.209.533,64`), sehingga pola tersebut kuat: satu transaksi penuh dikeluarkan, bukan ada measure yang salah.

## 11. Bagaimana selisih rekonsiliasi dijelaskan sampai tuntas?

```text
baris:    3950 - 3911 = 39
penjelasan: 39 terkarantina + 0 batal + 0 belum di staging + 0 belum masuk fakta = 39

nilai:    1.549.604.924,41 - 1.545.395.390,77 = 4.209.533,64
penjelasan: nilai 39 transaksi di karantina batch 3 = 4.209.533,64
```

Tidak ada sisa yang belum terjelaskan. Ini lebih kuat daripada mengatakan "kira-kira sesuai".

## 12. Apakah build dbt akhir benar-benar bersih?

`dbt build` memproses 32 node: 8 model + 24 test. Hasilnya **31 PASS, 1 WARN, 0 ERROR**. Satu-satunya warning adalah `keterlambatan_batch` dengan 145 baris, yang memang dikonfigurasi sebagai `warn`. `dbt test --store-failures` terpisah menghasilkan 23 PASS, 1 WARN, 0 ERROR dari 24 test; baris gagal warning tersimpan di `dbt_dbt_test__audit.keterlambatan_batch`.

## 13. Apa yang harus dilakukan berikutnya?

Prioritasnya mengikuti dampak nilai, bukan jumlah baris:

1. **A2** — 14 baris harga 1.000× (78,01% nilai batch). Tetapkan ambang harga wajar per produk, lalu karantina.
2. **A3** — 47 struk ganda (`4.058.422,27`). Tentukan mana salinan (id +500.000) dan karantina.
3. **A4** — 201 toko absen. Tambahkan SLA pengiriman dan rekonsiliasi daftar toko aktif.
4. **A6** — perbaiki pencatatan `member_id` di POS.
5. **A5** — tetapkan jendela finalisasi 3–15 hari agar angka historis tidak berubah diam-diam.
