# Bus Matrix Awal — Gudang Data NusaMart

Modul 01 · Sumber: `nusamart_oltp` (NusaMart ukuran kecil, seed 42)

## 1. Bus matrix

| Proses bisnis | Tanggal | Produk | Toko | Pelanggan | Promosi |
|---|:-:|:-:|:-:|:-:|:-:|
| Penjualan di kasir | ✓ | ✓ | ✓ | ✓ | ✓* |
| Persediaan harian | ✓ | ✓ | ✓ | | |
| Cakupan promosi | ✓ (2 peran) | ✓ | | | ✓ |
| Retur barang | ✓ (4 peran) | ✓ | ✓** | ✓** | |
| **Dipakai oleh** | **4 proses** | **4 proses** | **3 proses** | **2 proses** | **2 proses** |

Dimensi tambahan di luar lima kolom kerangka: `pegawai` (kasir) dipakai oleh Penjualan di kasir.

Hasil verifikasi skema: `promosi` punya `mulai` dan `selesai` (Tanggal berperan ganda 2); `retur` punya `tanggal_pengajuan`, `tanggal_disetujui`, `tanggal_barang_diterima`, `tanggal_dana_kembali` (Tanggal berperan ganda 4); `promosi_produk` hanya berisi kunci. Yang masih asumsi:

- `*` Tabel `transaksi_item` tidak memuat `promosi_id`. Hubungan penjualan ke promosi diasumsikan diturunkan dari `promosi_produk` (produk tercakup promosi) dan rentang tanggal `promosi`. Aturan pemetaannya diputuskan di Modul 2.
- `**` `retur` tidak punya kolom toko atau pelanggan, hanya `transaksi_id`, sehingga keduanya diturunkan lewat struk asal. Pelanggan pada retur bisa NULL, sama seperti pada transaksi.

## 2. Grain dan alasan pemilihan

### Penjualan di kasir

> Satu baris fakta mewakili satu produk pada satu baris struk penjualan di satu toko pada satu waktu.

Alasan: ini grain paling halus yang tersedia di sumber (satu baris `transaksi_item`). Grain yang lebih kasar (per struk, per toko per hari) bisa diturunkan dari sini, tetapi tidak sebaliknya. Kalimat grain menyebut toko karena `nomor_struk` tidak unik global (179 nilai berbeda dari 34.986 struk). Fakta: kuantitas, diskon, subtotal, margin.

### Persediaan harian

> Satu baris fakta mewakili saldo satu produk di satu toko pada satu hari.

Alasan: sumber `persediaan_harian` sudah mencatat satu baris per `(tanggal, toko_id, produk_id)`, dan itu grain terhalus yang ada. Memilih grain lebih kasar (mingguan) akan membuang informasi harian yang tidak bisa dipulihkan. Saldo bersifat semi-aditif: boleh dijumlahkan lintas produk dan toko, tetapi tidak lintas waktu (harus dirata-rata atau diambil saldo akhir periode). Fakta: saldo awal, masuk, keluar, saldo akhir. Profiling C.4: saldo konsisten (0 baris tidak cocok).

### Cakupan promosi

> Satu baris fakta mewakili satu produk yang tercakup oleh satu program promosi.

Alasan: sumber `promosi_produk` berkunci `(promosi_id, produk_id)`, sehingga grain ini adalah satu-satunya yang wajar. Tabel ini **factless fact table**: peristiwanya (produk tercakup promosi) dicatat tanpa measure numerik; yang dihitung adalah jumlah baris. Gunanya menjawab pertanyaan tentang produk yang seharusnya berpromosi tetapi tidak terjual, sesuatu yang tidak tampak dari fakta penjualan saja.

### Retur barang

> Satu baris fakta mewakili satu produk yang dikembalikan pada satu retur dari satu struk penjualan.

Alasan: sumber `retur_item` berkunci `(retur_id, produk_id)` dan itu grain terhalus. Grain per retur (kepala) kehilangan informasi produk. Volume kecil (69 retur, 141 baris item), tetapi dimensi produk dan toko penting untuk analisis alasan retur. Fakta: kuantitas retur (satu-satunya measure di `retur_item`). Sumber tidak menyimpan nilai rupiah retur; nilainya harus diturunkan dari baris struk asal, dan karena pasangan `(transaksi_id, produk_id)` tidak dijamin unik, penurunan ini berisiko ambigu. Empat kolom tanggal pada `retur` (pengajuan, disetujui, barang diterima, dana kembali) menunjukkan siklus hidup retur; `alasan` dan `status` berkardinalitas rendah (kandidat junk dimension).

## 3. Conformed dimension

Dimensi yang dipakai lebih dari satu proses harus punya definisi tunggal di seluruh gudang data:

| Dimensi | Dipakai oleh | Status | Alasan |
|---|---|---|---|
| Tanggal | 4 proses | Conformed | Kalender yang sama untuk semua proses; retur dan promosi memakainya sebagai role-playing. |
| Produk | 4 proses | Conformed | `sku` harus punya satu definisi, satu kategori, satu hierarki di seluruh proses. |
| Toko | 3 proses (penjualan, persediaan, retur) | Conformed | Membandingkan penjualan dengan stok dan retur per toko hanya valid bila `dim_toko` sama. |
| Pelanggan | 2 proses (penjualan, retur) | Calon conformed | Retur hanya bermakna per pelanggan bila definisinya sama dengan penjualan; baris unknown wajib konsisten. |
| Promosi | 2 proses (penjualan, cakupan promosi) | Calon conformed | Perbandingan cakupan dengan realisasi penjualan memerlukan `dim_promosi` yang sama. |

Dimensi **Produk**, **Tanggal**, dan **Toko** adalah tulang punggung perbandingan antarproses di Modul 4, misalnya penjualan vs stok per toko per hari.
