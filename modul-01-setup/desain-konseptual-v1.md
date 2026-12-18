# Dokumen Desain Gudang Data - NusaMart (Konseptual v1)

Modul 01 · Rilis dataset: NusaMart ukuran kecil, seed 42 · Sumber: `nusamart_oltp`, schema `nusamart`

## Konteks dan Tujuan Bisnis

NusaMart adalah peritel dengan 240 toko di 7 provinsi dan sekitar 180.000 produk. Sistem operasionalnya (`nusamart_oltp`) dirancang untuk mencatat transaksi, sedangkan gudang data (`nusamart_dw`) dirancang untuk menjawab pertanyaan analitik atas banyak transaksi sekaligus.

Empat pertanyaan bisnis yang harus dapat dijawab gudang data ini (dijawab kembali lewat dashboard pada Modul 9):

1. Kategori produk mana yang kontribusi penjualannya turun lebih dari 10 persen di Provinsi Lampung pada kuartal terakhir 2025 dibandingkan kuartal sebelumnya?
2. Berapa pangsa nilai penjualan dari pelanggan bermember dibandingkan pembeli tanpa kartu, per bulan, selama dua tahun data (2024–2025)?
3. Sepuluh produk mana yang nilai diskonnya terbesar tetapi margin rupiahnya terendah pada tahun 2025, dan di tipe toko mana produk itu terjual?
4. Pada jam berapa dan di tipe toko mana nilai penjualan per struk tertinggi, dan apakah polanya berbeda antara akhir pekan dan hari kerja?

**Asumsi status:** "nilai penjualan" pada keempat pertanyaan hanya menghitung transaksi berstatus SELESAI. Transaksi BATAL (730) dan PENDING (170) dikecualikan dari angka pendapatan (lihat keputusan terbuka).

Pertanyaan 2 hanya dapat dijawab bila pembeli tanpa kartu tetap dimuat, bukan dibuang.

## Proses Bisnis

**Penjualan di kasir.**

Proses ini menghasilkan jejak paling halus di sumber (satu baris per produk per struk), sehingga grain yang lebih kasar (per struk, rekap harian per toko) dapat diturunkan darinya, tetapi tidak sebaliknya. Proses ini juga menjawab pertanyaan yang paling sering diajukan manajemen ritel: apa yang terjual, di mana, kapan, dan kepada siapa.

Tiga proses lain dicakup pada bus matrix: persediaan harian, cakupan promosi, dan retur barang.

## Grain

> **Satu baris fakta mewakili satu produk pada satu baris struk penjualan di satu toko pada satu waktu.**

| Uji | Hasil |
|---|---|
| Dipahami manajer toko tanpa penjelasan tambahan? | Ya. Kalimat hanya memakai istilah struk, produk, toko, dan waktu. |
| Bebas nama tabel dan kolom? | Ya. Tidak ada `transaksi_item`, `produk_id`, atau `waktu_transaksi`. |
| Dapat menunjuk satu baris sumber sebagai satu baris fakta? | Ya. Satu baris `transaksi_item` berpadanan satu lawan satu dengan satu baris fakta. |

Catatan dari inventaris:

- Kalimat grain sengaja menyebut **toko**. Temuan C.2: `nomor_struk` tidak unik secara global (34.986 struk, hanya 179 nilai berbeda; `ST00000001` dipakai 240 toko). Keunikan hanya berlaku pada pasangan `(toko_id, nomor_struk)`.
- Kunci baris fakta adalah `transaksi_item_id`. Pasangan `(transaksi_id, produk_id)` kebetulan unik (0 duplikat) tetapi tidak dijamin constraint, jadi tidak dijadikan dasar grain.
- Konsekuensi untuk Modul 2: `nomor_struk` disimpan sebagai degenerate dimension **bersama** identitas toko, tidak sendirian.

## Dimensi

| Dimensi | Kunci alami | Atribut yang menarik untuk analisis |
|---|---|---|
| dim_tanggal | tanggal | tahun, kuartal, bulan, nama bulan, minggu, nama hari, penanda akhir pekan |
| dim_produk | sku | nama_produk, merek, satuan, berat_gram, kategori utama, subkategori, harga_jual, harga_pokok, aktif |
| dim_toko | kode_toko | nama_toko, kota, provinsi, tipe_toko, luas_m2, tanggal_buka |
| dim_pelanggan | kode_member | segmen, kota, tanggal_daftar, jenis_kelamin, kelompok usia (dari tanggal_lahir); nama tidak dimasukkan ke analisis |
| dim_pegawai | pegawai_id | nama, peran, toko_id (penempatan), tanggal_masuk |
| dim_promosi | kode_promo | nama_promosi, tipe, mulai, selesai |

**Kandidat junk dimension:** `metode_bayar` (5 nilai) dan `status` (3 nilai). Keduanya berkardinalitas rendah dan tanpa atribut lain.

**Dimensi waktu:** rentang transaksi 1 Jan 2024 sampai 30 Des 2025, 730 hari bertransaksi dari 730 hari kalender (tanpa hari bolong). Ini menentukan rentang `dim_tanggal` di Modul 2. Bila jam ikut dianalisis (pertanyaan 4), jam dipisah sebagai dimensi atau atribut terpisah, tidak dilebur ke `dim_tanggal`.

### Kolom yang berpotensi berubah (risiko SCD, ditangani di Modul 3)

| Dimensi | Kolom | Catatan |
|---|---|---|
| dim_produk | kategori_id | Sistem operasional menimpa nilai lama, padahal laporan lalu harus memakai kategori saat itu. |
| dim_produk | harga_jual, aktif | Harga disesuaikan berkala; 10.978 produk kini nonaktif. |
| dim_produk | harga_pokok | Dipakai menghitung margin. Bila dibaca dari `produk` saat pelaporan, margin tahun lalu memakai biaya hari ini. |
| dim_pelanggan | kota, segmen | Pelanggan pindah kota atau naik segmen. |
| dim_pegawai | toko_id (penempatan) | Kasir dapat dimutasi antartoko. |
| dim_toko | tipe_toko, luas_m2 | Toko dapat berganti tipe atau diperluas. |

### Catatan hasil profiling yang memengaruhi dimensi

- **dim_pelanggan:** `pelanggan_id` NULL pada 14.059 dari 34.986 struk (40,18%). Ini fakta bisnis sah (pembeli tanpa kartu), bukan kerusakan. Baris ini tidak dibuang, melainkan dipetakan ke baris *unknown* (Modul 5). `kode_member` tidak dideklarasikan unik, jadi keunikannya perlu diuji sebelum dipakai sebagai kunci alami. `tanggal_lahir` bermasalah (2.736 kosong, 72 di masa depan, 59 sebelum 1920), sehingga kelompok usia perlu aturan untuk nilai tidak valid.
- **dim_produk:** 363 produk tanpa kategori; `kategori_id` tanpa foreign key (0 yatim saat ini, tetapi tidak dijamin); 5.510 produk tanpa berat.
- **dim_toko:** kardinalitas rendah (7 provinsi, 23 kota, 4 tipe toko), cocok sebagai atribut dimensi.

## Fakta dan Ukuran

| Measure | Asal | Keteraditifan | Alasan |
|---|---|---|---|
| kuantitas | `transaksi_item.kuantitas` | Aditif | Jumlah unit terjual dapat dijumlahkan lintas hari, toko, dan produk. |
| nilai_kotor | kuantitas × harga_satuan | Aditif | Rupiah sebelum diskon. |
| diskon | `transaksi_item.diskon` | Aditif | Rupiah potongan. |
| subtotal | `transaksi_item.subtotal` | Aditif | Rupiah yang dibayar untuk baris itu. |
| harga_satuan | `transaksi_item.harga_satuan` | Non-aditif | Menjumlahkan harga satuan tidak bermakna. Disimpan untuk harga rata-rata tertimbang (nilai_kotor ÷ kuantitas), tidak boleh di-SUM. |
| margin | subtotal − kuantitas × harga_pokok | Aditif | Disimpan dalam rupiah. Persentase margin tidak disimpan karena rasio non-aditif; yang disimpan pembilang (margin) dan penyebut (subtotal). |

Semua measure aditif terhadap dimensi waktu. Tidak ada measure semi-aditif pada proses ini (saldo persediaan adalah contoh semi-aditif, tetapi itu milik proses persediaan harian).

Risiko kualitas data pada measure (dari C.4, ditindaklanjuti di modul berikutnya):

- 64 baris dengan `subtotal` ≠ kuantitas × harga_satuan − diskon. Perlu diputuskan subtotal sumber atau hasil hitung ulang yang dipakai.
- 36 baris kuantitas tidak positif, 51 harga satuan tidak positif, 52 diskon negatif, 59 subtotal negatif.

## Model Konseptual

### Bus matrix

| Proses bisnis | Tanggal | Produk | Toko | Pelanggan | Promosi |
|---|---|---|---|---|---|
| Penjualan di kasir | ✓ | ✓ | ✓ | ✓ | ✓* |
| Persediaan harian | ✓ | ✓ | ✓ | | |
| Cakupan promosi | ✓ | ✓ | | | ✓ |
| Retur barang | ✓ | ✓* | ✓* | ✓* | |
| **Jumlah proses pemakai** | **4** | **4** | **3** | **2** | **2** |
| **Conformed dimension?** | **Ya (utama)** | **Ya (utama)** | **Ya** | **Ya** | **Ya** |

Tanda * = diturunkan, bukan kolom langsung di sumber (lihat Asumsi).

**Grain tiap proses:**

- **Penjualan di kasir:** satu produk pada satu baris struk di satu toko pada satu waktu.
- **Persediaan harian:** satu produk di satu toko pada satu hari (sesuai PK `tanggal, toko_id, produk_id`).
- **Cakupan promosi:** satu produk yang tercakup dalam satu promosi.
- **Retur barang:** satu produk pada satu retur (sesuai PK `retur_id, produk_id`).

**Conformed dimension:** semua dimensi dipakai dua proses atau lebih, sehingga semuanya calon conformed dimension. Tanggal dan Produk paling kritis karena dipakai keempat proses. Definisi "produk" dan "kategori" harus tunggal di seluruh gudang; bila berbeda antara penjualan dan persediaan, perbandingan lintas proses di Modul 4 (misalnya penjualan vs stok per produk) menghasilkan angka yang tidak bisa disandingkan.

### Latihan 1.1 - Hierarki kategori

Hierarki `kategori` ditelusuri dengan `WITH RECURSIVE` (rincian query dan hasil ada di `latihan-01-1.md`).

- Kedalaman maksimum: 2 level (5 kategori utama, 10 subkategori terjangkau).
- Tabel `kategori` berisi 16 baris, sedangkan penelusuran dari akar hanya menjangkau 15, sehingga 1 kategori sisanya adalah yatim: kategori 99 ("Kategori Yatim") menunjuk induk 8888 yang tidak ada. Tidak ada lingkaran acuan.
- Konsekuensi: hierarki seragam dua level, jadi kategori diratakan menjadi dua kolom (`kategori_utama`, `subkategori`) di `dim_produk` tanpa snowflake. Kategori yatim atau melingkar dipetakan ke "Tidak diketahui".

### Latihan 1.2 - Menakar satu anomali

Rincian query dan hasil ada di `latihan-01-2.md`.

- **Temuan (C.4):** 36 baris `transaksi_item` dengan `kuantitas` ≤ 0, misalnya item 2934 (kuantitas -6, subtotal -654.233,04).
- **Keputusan:** dipertahankan apa adanya dengan penanda (flag), misalnya kolom `is_koreksi` pada tabel fakta.
- **Alasan:** dugaan penyebabnya koreksi transaksi yang dicatat sebagai baris negatif. Bila dibuang, penjualan bersih menjadi lebih besar dari kenyataan dan jejak audit hilang. Bila diperbaiki (dibalik menjadi positif), kita mengubah makna transaksi berdasarkan tebakan, dan sumber memang read-only. Dengan penanda, analis dapat memilih menyertakan atau mengecualikan koreksi.
- **Pihak berwenang:** Manajer Operasional Toko (asal pencatatan koreksi) bersama Manajer Keuangan (dampak ke pendapatan). Tim gudang data hanya menyiapkan mekanisme penanda.

## Asumsi dan Batasan

**Keputusan terbuka:**

1. Transaksi BATAL (730) dan PENDING (170): dimuat dengan penanda atau disaring sejak awal. Keputusan mengikuti jawaban Pertanyaan Analisis no. 3; arah sementara adalah dimuat dengan penanda (status di junk dimension) dan analitik hanya menampilkan SELESAI.
2. Sumber `subtotal` yang dipakai untuk 64 baris tidak cocok (subtotal sumber atau hasil hitung ulang).
3. Wewenang memutuskan perlakuan baris anomali ada pada pihak bisnis NusaMart, bukan pada tim gudang data.

**Asumsi bus matrix:**

- Produk, Toko, dan Pelanggan pada retur diturunkan lewat `transaksi` asal, karena `retur` hanya punya FK ke `transaksi` (produk sudah ada di `retur_item`).
- Promosi pada penjualan tidak ada sebagai kolom di `transaksi_item`; keterkaitannya hanya dapat diturunkan dari `promosi_produk` dan rentang tanggal promosi.
- Cakupan promosi tidak punya toko di sumber (`promosi_produk` hanya promosi dan produk), sehingga kolom Toko dikosongkan.

**Anomali pada tabel fakta:** perlakuan baris kuantitas tidak positif mengikuti keputusan Latihan 1.2 di atas (dipertahankan dengan penanda).

**Batasan:** semua angka berasal dari rilis NusaMart ukuran kecil (seed 42) dan perlu diperiksa ulang bila dataset berubah. Data sumber bersifat read-only; perbaikan kualitas dilakukan di staging atau gudang.
