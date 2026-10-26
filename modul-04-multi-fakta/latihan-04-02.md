# Latihan-04-02 Pergudangan data
> by : Naufal Aziz Ferdian

# Dengan 180.000 produk, 240 toko, dan 365 hari, berapa baris yang dihasilkan dalam setahun bila seluruh kombinasi dicatat?

1576800000 baris

# Bandingkan dengan jumlah baris fakta_penjualan Anda. Mana yang lebih besar?

tabel fakta saya berisi 97.939 baris baris, lebih kecil dari dari perkiraan tadi

# Usulkan satu cara mengurangi ukuran itu tanpa kehilangan kemampuan menjawab pertanyaan persediaan, lalu sebutkan apa yang dikorbankan.
Salah satu caranya adalah menyimpan snapshot persediaan hanya saat ada perubahan (change-based snapshot), bukan setiap hari untuk setiap kombinasi. Baris baru dibuat hanya ketika stok produk di suatu toko berubah, yaitu karena penjualan, penerimaan barang, retur, atau penyesuaian. Setiap baris diberi tanggal_berlaku dan tanggal_berakhir. Produk yang tidak bergerak tidak menambah baris sama sekali.

Alternatif lain adalah snapshot mingguan atau bulanan, dengan transaksi harian disimpan terpisah.

Yang dikorbankan:

Kueri jadi lebih rumit. Untuk mengetahui stok pada tanggal tertentu, Anda harus mencari baris yang rentang tanggalnya mencakup tanggal itu (WHERE tgl BETWEEN tanggal_berlaku AND tanggal_berakhir), bukan sekadar membaca satu baris.
Agregasi per hari lebih lambat. Pertanyaan seperti “rata-rata stok harian per kategori” butuh dihitung ulang dari rentang, atau harus dibangun dulu tabel kalender.
Cara menghitung ETL berubah. Menutup baris lama dan membuka baris baru harus ditangani dengan benar. Kesalahan di sini membuat riwayat stok bolong atau tumpang tindih.
Kalau memakai snapshot mingguan, Anda kehilangan detail harian. Kejadian seperti stok habis di tengah minggu tidak akan terlihat.

Pertanyaan persediaan seperti stok pada suatu tanggal, produk yang sering kehabisan, dan perputaran stok tetap bisa dijawab. Biayanya ada di kerumitan kueri dan ETL, bukan di kemampuan menjawab.