# Jawaban Pertanyaan Analisis — Tugas Individu Modul 09

## Identitas

| Komponen | Isi |
|---|---|
| Nama | Naufal Aziz Ferdian|
| NIM | 124450116 |
| Kelas | RC |
| Tanggal | 25 November 2026 |

---

## Soal 1

**Pertanyaan:** Dashboard Anda menampilkan total penjualan nasional yang berbeda dari angka yang dibawa bagian keuangan. Uraikan langkah penelusuran Anda secara berurutan, dan sebutkan pada langkah mana perbedaan itu paling mungkin ditemukan.

**Jawaban:**

Langkah penelusuran dimulai dari angka dashboard (Chart 1) dengan filter yang sama dengan laporan keuangan. Pertama, saya menjalankan query agregasi ke view mart (`mart.v_penjualan_bulanan`) untuk periode yang sama. Jika angkanya berbeda, saya membandingkannya dengan query langsung ke tabel fakta (`fakta_penjualan`). Perbedaan paling mungkin ditemukan di sini: jika dashboard berbeda dari mart dan fakta, berarti dataset CSV belum dibentuk ulang (stale), sehingga snapshot-nya adalah data lama. Namun, jika dashboard, mart, dan fakta ternyata **sama persis** dan hanya angka keuangan yang berbeda, maka perbedaan bukan di lapisan teknis internal, melainkan pada **definisi**. Saya akan melacak ke staging dan sumber (Modul 2) dengan filter status yang sama (hanya `SELESAI`), karena gudang data menyaring transaksi BATAL (2.061 baris) dan 137 baris dikarantina. Kemungkinan besar bagian keuangan menghitung pendapatan kotor (termasuk BATAL/PENDING), sedangkan gudang data hanya menghitung pendapatan bersih dari transaksi selesai.

## Soal 2

**Pertanyaan:** Seorang rekan mengusulkan agar seluruh chart dibangun langsung dari fakta_penjualan, bukan dari mart, supaya angkanya selalu paling segar. Sebutkan apa yang diperolehnya dan apa yang dibayarnya, lalu kaitkan dengan pengukuran Modul 6.

**Jawaban:**

Jika seluruh chart dibangun langsung dari `fakta_penjualan`, rekannya akan memperoleh data yang paling segar karena menghindari risiko mart yang belum disegarkan (stale) setelah fakta berubah. Namun, ia harus membayar dengan biaya I/O yang jauh lebih besar: query agregasi harus memindai jutaan baris tabel fakta setiap kali dashboard dibuka, bukan membaca tabel agregat atau view yang sudah diringkas. Terkait pengukuran Modul 6, hal ini merujuk pada trade-off antara "halaman yang disentuh" (buffer) dan "kesegaran data". Berdasarkan catatan optimisasi saya, query langsung ke fakta membaca ribuan halaman I/O, sedangkan membaca tabel agregat yang sudah diringkas hanya butuh puluhan halaman. Jadi, membangun chart langsung dari fakta memang memberikan kesegaran data, tetapi dengan harga beban database yang jauh lebih besar.

## Soal 3

**Pertanyaan:** Pada chart keempat Anda menyandingkan penjualan dan persediaan. Jelaskan mengapa kedua angka itu tidak boleh diperoleh dari satu query yang men-join kedua fact table, dan apa yang akan terjadi pada angkanya bila aturan itu dilanggar.

**Jawaban:**

Penjualan dan persediaan tidak boleh di-join langsung di level tabel fakta karena perbedaan grain. Fakta penjualan berbutir transaksi per baris, sedangkan fakta persediaan berbutir harian per produk per toko. Jika di-join langsung pada kunci produk dan tanggal, akan terjadi penggandaan baris: satu produk yang terjual 5 kali dalam sehari akan membuat saldo persediaan hari itu ikut terhitung 5 kali, sehingga total unit terjual membengkak sebesar jumlah baris persediaan (contoh di modul: 176 baris penjualan × 4.216 baris persediaan membuat unit naik 4.216 kali lipat). Selain itu, saldo bersifat semi-aditif (tidak boleh dijumlahkan lintas waktu, harus dirata-rata), sehingga join langsung juga membuat agregasi saldo menjadi salah. Join langsung juga bisa menghasilkan 0 baris jika tidak ada irisan kunci, yang berbahaya karena bisa disalahartikan sebagai "tidak ada data" padahal sebenarnya query-nya salah. Solusinya adalah drill-across: agregasi masing-masing fakta ke level yang sama (bulan, kategori, provinsi) terlebih dahulu, baru digabung dengan `FULL OUTER JOIN` seperti pada view `mart.v_penjualan_lawan_persediaan`.
