# Kebijakan pada setiap atribut
>by : Naufal Aziz Ferdian


| Atribut | Tipe SCD | Alasan |
|---|---|---|
| `sku` | Type 0 | Identitas produk, tidak pernah berubah; perubahan sku berarti produk baru. |
| `nama_produk` | Type 1 | Perubahan nama umumnya koreksi ejaan atau penyeragaman, bukan peristiwa bisnis yang perlu dianalisis menurut waktu. |
| `merek` | Type 2 | Pergantian merek mengubah cara produk dianalisis; penjualan lama harus tetap tercatat di bawah merek lama. |
| `kategori` | Type 2 | Laporan per kategori harus menempatkan penjualan lama pada kategori yang berlaku saat itu. |
| `sub_kategori` | Type 2 | Mengikuti `kategori`; keduanya berpindah bersama. |
| `harga_jual` | Type 2 | Harga menentukan margin; transaksi lama harus dibandingkan dengan harga yang berlaku saat transaksi. |
| `berat_gram` | Type 1 | Koreksi data fisik, bukan peristiwa bisnis; nilai lama yang keliru tidak berguna bagi laporan. |
| `satuan` | Type 1 | Koreksi data master; tidak mengubah makna penjualan lama. |


