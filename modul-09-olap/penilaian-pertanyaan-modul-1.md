# Penilaian Pertanyaan Bisnis Modul 1

| Komponen | Isi |
|---|---|
| Nama | Naufal Aziz Ferdian |
| NIM | 124450116 |
| Kelas | RC |
| Tanggal | 25 November 2026 |

## Tujuan

Menilai sejauh mana empat pertanyaan bisnis yang dirumuskan pada Modul 1 dapat dijawab oleh gudang data (warehouse) dan dashboard yang dibangun pada Modul 9.

## Penilaian

| No | Pertanyaan Bisnis | Status | Alasan |
|---|---|---|---|
| 1 | Kategori produk mana yang kontribusi penjualannya turun lebih dari 10 persen di Provinsi Lampung pada kuartal terakhir 2025 dibandingkan kuartal sebelumnya? | **Terjawab penuh** | Dijawab oleh Chart Tambahan 1. Penurunan lebih dari 10% terlihat pada kategori (tanpa kategori), Elektronik, dan Minuman. |
| 2 | Berapa pangsa nilai penjualan dari pelanggan bermember dibandingkan pembeli tanpa kartu, per bulan, selama dua tahun data (2024–2025)? | **Tidak terjawab** | Tabel fakta tidak menyimpan status member/non-member secara eksplisit (semua transaksi memiliki `pelanggan_key`). Informasi ini hilang saat transformasi dari sumber ke gudang. |
| 3 | Sepuluh produk mana yang nilai diskonnya terbesar tetapi margin rupiahnya terendah pada tahun 2025, dan di tipe toko mana produk itu terjual? | **Terjawab sebagian** | Dijawab oleh Chart Tambahan 2. Namun, margin tidak dapat dihitung karena atribut `harga_pokok` tidak dibawa ke tabel fakta. Analisis hanya sebatas diskon dan penjualan. |
| 4 | Pada jam berapa dan di tipe toko mana nilai penjualan per struk tertinggi, dan apakah polanya berbeda antara akhir pekan dan hari kerja? | **Tidak terjawab** | Dataset dashboard saat ini berbutir bulanan, sehingga tidak bisa menampilkan analisis per jam. Diperlukan dataset baru dengan grain yang lebih halus (per transaksi/jam). |

## Analisis Tambahan

**Mengapa pertanyaan nomor 2 dan 4 tidak terjawab?**

- **Pertanyaan 2:** Saat pemetaan pelanggan di Modul 5, pembeli tanpa kartu (Non-Member) tidak dibedakan secara eksplisit di `fakta_penjualan`, sehingga keduanya menyatu. Perbaikan desain: menambahkan atribut status member di `dim_pelanggan`.
- **Pertanyaan 4:** Dataset yang dibentuk untuk dashboard Modul 9 (`ds-penjualan-bulanan.csv`) sudah diagregasi per bulan. Analisis per jam membutuhkan query langsung dari fakta transaksi tanpa agregasi bulanan.

## Kesimpulan

Dari empat pertanyaan bisnis Modul 1, satu terjawab penuh (Pertanyaan 1), satu terjawab sebagian (Pertanyaan 3), dan dua tidak terjawab (Pertanyaan 2 dan 4). Temuan ini menunjukkan adanya atribut yang hilang saat transformasi (status member) dan batasan grain pada dataset dashboard.
