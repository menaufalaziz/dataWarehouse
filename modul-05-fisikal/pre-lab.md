# Pre-lab
> Naufal Aziz Ferdian 124450116


## a. Harga produk NusaMart dicatat dalam rupiah. Apakah rupiah memiliki satuan pecahan yang dipakai di kasir? Apa akibatnya bagi pilihan tipe data NUMERIC(12,2)?

Secara resmi rupiah punya satuan pecahan, yaitu sen (1 rupiah = 100 sen), dan ISO 4217 mencatat dua digit desimal. Dalam praktik kasir, sen tidak dipakai. Uang logam sen sudah tidak beredar, harga di rak dan di struk berupa rupiah bulat, dan total belanja sering dibulatkan.

Akibatnya pada NUMERIC(12,2):

Dua digit desimal itu hampir selalu .00. Skala 2 memberi kesan ada sen yang dicatat, padahal tidak ada.
Kapasitasnya terpakai untuk desimal. Ruang 12 digit dengan skala 2 hanya menyisakan 10 digit bulat, sehingga nilai maksimumnya Rp 9.999.999.999,99 (sekitar Rp 10 miliar).
Skala 2 masih beralasan bila ETL menyimpan hasil hitung turunan yang menghasilkan pecahan, misalnya alokasi diskon proporsional per baris atau PPN per baris (1.234 × 11% = 135,74). Jika itu yang terjadi, tetapkan aturan pembulatan dan ikuti secara konsisten.

Untuk harga dan nilai yang dicatat kasir, NUMERIC(14,0) atau BIGINT lebih jujur terhadap datanya. Tipe FLOAT atau REAL tetap tidak boleh dipakai untuk uang, karena tidak eksak.

Kuantitas berbeda dari uang. Barang timbangan dijual dalam kilogram, sehingga jumlah dengan desimal masuk akal. Nilai 2.00 dan 1.00 pada tangkapan layar Anda kemungkinan kolom seperti itu.

## b. Berapa nilai transaksi terbesar yang mungkin terjadi di NusaMart? Apakah INTEGER memadai untuk menyimpannya?

INTGETER memiliki nilia ... sehingga jika untuk menyimpan nilai sen seperti pada data lebih baik menggunakan NUMERIC(12,2). Dengan Numeric memberikan nilai padding yang lebih banyak.

## c. Sebutkan satu kolom pada tabel fakta Anda yang tipenya menurut Anda terlalu besar, beserta alasannya.

kolom subtotal lebih menggunakan NUMERIC(14,0)