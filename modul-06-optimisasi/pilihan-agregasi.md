# Pilihan Agregasi untuk NusaMart

## Identitas
- Nama: Naufal Aziz Ferdian
- NIM: 124450116
- Kelas: RC
- Tanggal: 12 November 2026

## Ringkasan Pilihan
Saya memilih aggregate table untuk NusaMart, bukan materialized view. Pertanyaan analitik yang paling sering diajukan adalah penjualan per kategori, provinsi, dan bulan. Data fakta terus bertambah sepanjang hari, tetapi yang berubah hanya sebagian kecil (data kemarin atau bulan berjalan). Aggregate table memungkinkan penyegaran sebagian hanya pada bulan yang berubah, sedangkan materialized view selalu menghitung ulang seluruh isi.

## Asumsi Beban Kerja
- Pertanyaan penjualan per kategori-provinsi-bulan diajukan sekitar 200 kali per hari oleh dashboard, analis, dan laporan otomatis.
- Data dituntut segar paling lambat 1 jam setelah transaksi tercatat.
- Sumber data bertambah sekitar 200.000 baris fakta per bulan. Setiap hari, baris yang berubah hanya pada satu bulan berjalan.
- Pengguna tidak membutuhkan data real-time per detik.

## Pengukuran Ruang
Angka ini dari dataset 100 ribu baris (sesuai arahan dosen). Pada dataset 5 juta baris, ruang akan lebih besar, tetapi perbandingan agregat terhadap fakta tetap sekitar 1:1.000 atau lebih kecil.

| Objek | Ukuran |
|---|---:|
| Tabel fakta | 448 MB (setelah partisi) |
| Aggregate table | 200 kB |
| Materialized view | 216 kB |

Ruang bukan faktor pembeda: keduanya sama-sama kecil dibandingkan tabel fakta.

## Pengukuran Waktu Penyegaran
Waktu penyegaran diukur dengan `\timing on` pada psql.

| Tindakan | Waktu |
|---|---:|
| Penyegaran sebagian aggregate table (satu bulan) | 159 ms |
| Penyegaran penuh materialized view | 783 ms |
| Proyeksi 5x data pada aggregate table | tetap sekitar 159 ms |
| Proyeksi 5x data pada materialized view | sekitar 3,9 detik |

Penyegaran sebagian aggregate table tidak naik 5 kali lipat karena hanya membaca satu partisi bulan yang berubah. Penyegaran penuh materialized view tumbuh sebanding dengan seluruh data.

## Alasan Pilihan
- Data berubah hanya sebagian kecil setiap hari. Aggregate table memungkinkan penyegaran satu bulan dalam satu transaksi.
- Penyegaran penuh materialized view mengunci pembaca selama proses berlangsung. Pada dashboard yang dipakai sepanjang hari, penguncian ini mengganggu.
- Ruang bukan faktor pembeda.

## Kondisi yang Akan Mengubah Pilihan
Saya akan beralih ke materialized view jika data fakta berhenti tumbuh besar (kurang dari 100.000 baris), atau pemakaian dashboard hanya terjadi pada jam tertentu sehingga penguncian tidak mengganggu. Sebaliknya, saya tetap memakai aggregate table bila data terus tumbuh melebihi 50 juta baris atau dashboard dipakai lebih dari 12 jam sehari.
