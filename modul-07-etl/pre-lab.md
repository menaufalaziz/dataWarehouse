    # Pre-Lab Modul 07 — ETL Multi-Sumber

## Identitas

- Nama: Naufal Aziz Ferdian
- NIM: 124450116
- Kelas: Pergudangan Data
- Tanggal: 14 November 2026

---

## a. Konflik Satuan Berat

**Kesalahan yang muncul:** Bila sumber barat (kilogram) dimuat apa adanya ke
gudang yang sama dengan sumber utama (gram), nilai berat produk dari sumber
barat akan tercatat sekitar seribu kali lebih kecil dari nilai sebenarnya.
Produk yang beratnya 2,5 kg akan tersimpan sebagai 2,5 di kolom `berat_gram`,
padahal seharusnya 2.500. Akibatnya, laporan analitik yang melibatkan berat
produk — misalnya estimasi biaya pengiriman atau pengelompokan produk berdasarkan
berat — akan menghasilkan angka yang salah untuk seluruh produk dari sumber
barat.

**Mengapa tidak menimbulkan galat:** Kolom `berat_gram` bertipe `NUMERIC`, yang
menerima nilai 2,5 maupun 2.500 dengan sama sahnya. Basis data tidak mengenal
konsep satuan — ia hanya menyimpan angka. Tidak ada constraint yang memeriksa
apakah nilai berat masuk akal secara bisnis, sehingga pemuatan berjalan tanpa
error, tanpa peringatan, dan tanpa satu pun baris yang masuk ke karantina.
Kesalahan ini hanya terlihat bila seseorang membandingkan sebaran nilainya
dengan sumber lain, sebagaimana dilakukan pada query Bagian B.2 praktikum.

---

## b. Object Identification: "Siti Nurhaliza" vs "SITI NUR HALIZA"

**Cara pertama — Normalisasi dan pencocokan string:**
Ubah kedua nama ke bentuk baku (huruf kecil semua, tanda baca dihapus, spasi
dirapatkan, gelar dibuang), lalu hitung kemiripan menggunakan algoritma seperti
`SequenceMatcher` atau Jaro-Winkler. "siti nurhaliza" dan "siti nur haliza"
akan menghasilkan skor yang tinggi karena perbedaannya hanya pada spasi di
dalam kata terakhir.

Risiko: Dua orang berbeda yang namanya memang mirip — misalnya "Siti Nurhaliza"
dan "Siti Nur Halimah" — dapat tergabung bila ambang dipilih terlalu longgar.
Kesalahan ini berdampak serius karena seluruh riwayat transaksi kedua orang
bercampur dan nyaris mustahil dipisahkan kembali.

**Cara kedua — Pencocokan dengan atribut tambahan (blocking):**
Selain kesamaan nama, periksa atribut lain yang dimiliki kedua catatan, seperti
kota domisili atau tanggal bergabung. Dua catatan dinyatakan orang yang sama
hanya bila nama mirip DAN atribut tambahannya juga cocok.

Risiko: Seseorang yang pindah kota atau mencantumkan kota berbeda di dua sistem
tidak akan pernah dikenali sebagai orang yang sama, sehingga satu orang
tercatat dua kali di gudang. Kesalahan ini lebih mudah ditemukan dan diperbaiki
daripada kesalahan penggabungan yang salah, tetapi tetap membuat analitik
pelanggan — seperti total pembelian seumur hidup — menjadi tidak akurat.

---

## c. Pipeline yang Idempoten

**Arti:** Pipeline disebut idempoten bila menjalankannya dua kali (atau lebih)
atas masukan yang sama menghasilkan keadaan basis data yang persis sama dengan
menjalankannya sekali. Tidak ada baris yang terduplikasi, tidak ada versi
dimensi tambahan yang terbentuk, dan tidak ada measure yang terhitung dua kali.
Sifat ini bukan kemewahan: pipeline gagal di tengah jalan adalah hal biasa, dan
satu-satunya penanganan yang aman adalah menjalankannya ulang. Pipeline yang
tidak idempoten memaksa pembersihan manual setiap kali terjadi kegagalan.

**Cara mengujinya:**

1. Jalankan pipeline untuk satu tanggal batch, lalu catat jumlah baris setiap
   tabel gudang (`dim_produk`, `dim_pelanggan`, `fakta_penjualan`,
   `staging.penjualan_gabungan`) dan isi `audit_muat`.

2. Jalankan pipeline untuk tanggal batch yang sama untuk kedua kalinya tanpa
   mengubah data sumber.

3. Bandingkan jumlah baris setelah jalan kedua dengan hasil jalan pertama.
   Pipeline dinyatakan idempoten bila seluruh angka identik — tidak ada baris
   baru di tabel fakta, tidak ada versi dimensi kembar (tidak ada natural key
   dengan lebih dari satu `baris_kini`), dan angka `baris_dimuat` di
   `audit_muat` sama persis.

4. Sebagai konfirmasi tambahan, jalankan query berikut setelah jalan kedua:

```sql
SELECT produk_id, COUNT(*) FROM gudang.dim_produk
WHERE  baris_kini GROUP BY produk_id HAVING COUNT(*) > 1;
```

Bila hasilnya kosong, tidak ada versi kembar yang terbentuk.
