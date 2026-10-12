# bridge-promosi-produk
> by: Naufal Aziz Ferdian

## 1. DDl bridge table beserta kunci dan constraint-nya

```sql
CREATE TABLE bridge_promosi_produk (
    promosi_key INTEGER NOT NULL REFERENCES dim_promosi (promosi_key),
    produk_key  INTEGER NOT NULL REFERENCES dim_produk  (produk_key),
    PRIMARY KEY (promosi_key, produk_key)
);
```

## 2. Mengapa `promosi_key` pada `fakta_penjualan` tidak cukup
Hubungan promosi dan produk adalah banyak-ke-banyak: satu promosi mencakup banyak produk, dan satu produk dapat ikut beberapa promosi pada periode yang sama. Menambahkan satu kolom promosi_key ke fakta hanya mengizinkan satu promosi per baris. Ada dua jalan keluar, dan keduanya bermasalah:

Memilih satu promosi per baris fakta. Keikutsertaan produk pada promosi lain hilang, sehingga pertanyaan "berapa penjualan produk yang tercakup promosi X" menghasilkan angka yang terlalu kecil untuk promosi yang kalah dipilih.
Menduplikasi baris fakta, satu per promosi. Grain berubah dari "satu produk per transaksi" menjadi "satu produk per transaksi per promosi". SUM(nilai_penjualan) lintas promosi lalu menghitung satu penjualan berkali-kali, dan total penjualan toko menjadi salah.

Bridge table memisahkan keanggotaan promosi–produk dari fakta, sehingga grain fakta tidak berubah.

## 3. Query: nilai penjualan produk yang tercakup promosi x 

```sql
SELECT SUM(f.nilai_penjualan) AS nilai_penjualan_promosi
FROM   fakta_penjualan f
JOIN   bridge_promosi_produk b ON b.produk_key  = f.produk_key
JOIN   dim_promosi p           ON p.promosi_key = b.promosi_key
WHERE  p.promosi_key = :promosi_key
  AND  f.tanggal >= p.tanggal_mulai
  AND  f.tanggal <= p.tanggal_selesai;
```

## 4. Apakah bridge memerlukan kolom bobot(allocation factor)
*Keputusan : tidak memerlukan bobot* karena pertanyaan yang dijawab adalah tentang cakupan ("penjualan produk yang tercakup promosi X"), bukan atribusi ("berapa bagian penjualan ini yang disebabkan promosi X").

Akibatnya bagi penjumlahan:

Nilai per promosi bersifat non-aditif. Jika produk A ikut promosi 1 dan 2, penjualan A dihitung penuh pada kedua promosi. Menjumlahkan nilai promosi 1 dan 2 akan melebihi penjualan sebenarnya.
Karena itu, laporan per promosi tidak boleh dijumlahkan menjadi total. Total lintas promosi dihitung dengan pola EXISTS di butir 3, bukan dengan SUM dari hasil per promosi.
Hasil per promosi harus diberi label sebagai "nilai penjualan produk yang tercakup", bukan "kontribusi promosi".

Bobot baru diperlukan bila manajemen ingin angka per promosi berjumlah tepat sama dengan total penjualan. Dalam kasus itu bridge ditambah kolom bobot NUMERIC(5,4) CHECK (bobot > 0 AND bobot <= 1), jumlah bobot semua promosi yang berlaku pada satu produk di satu periode harus 1, dan ukuran dikalikan bobot saat dijumlahkan. Bobot juga menambah beban pemeliharaan: setiap promosi baru atau berakhir mengharuskan bobot produk terkait dihitung ulang.








