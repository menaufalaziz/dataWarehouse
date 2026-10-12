# Jawaban analisis
> by : Naufal Aziz Ferdian

## 1. Bagian pemasaran memberi tahu bahwa harga sebuah produk sebenarnya sudah naik sejak dua bulan lalu, tetapi baru dilaporkan hari ini. Bagaimana Anda menyisipkan versi yang berlaku surut, dan apa yang harus dilakukan terhadap baris fakta yang sudah terlanjur menunjuk versi lama?

Intinya: dimensi dikoreksi dengan membelah versi yang mencakup tanggal berlaku surut, lalu baris fakta yang tanggalnya jatuh pada periode baru diarahkan ulang ke versi baru. Ini mengikuti prinsip bahwa setiap baris fakta harus menunjuk versi dimensi yang berlaku pada tanggal transaksinya.

Misalkan harga baru berlaku sejak tanggal T (dua bulan lalu), dan versi yang sedang aktif dimulai sebelum T.

### 1. menyisipkan versi berlaku surut
```sql
BEGIN;

-- 1. Tutup versi aktif pada tanggal T (bukan hari ini)
UPDATE dim_produk
SET    selesai_berlaku = :'tgl', baris_kini = FALSE
WHERE  produk_id = :produk_id
  AND  baris_kini
  AND  mulai_berlaku < :'tgl';

-- 2. Buka versi baru yang mulai di T; atribut lain disalin dari versi yang baru ditutup
INSERT INTO dim_produk (produk_id, sku, nama_produk, merek, kategori,
                        sub_kategori, satuan, berat_gram, harga_jual,
                        mulai_berlaku, selesai_berlaku, baris_kini, versi)
SELECT produk_id, sku, nama_produk, merek, kategori,
       sub_kategori, satuan, berat_gram, :harga_baru,
       :'tgl', DATE '9999-12-31', TRUE, versi + 1
FROM   dim_produk
WHERE  produk_id = :produk_id
  AND  selesai_berlaku = :'tgl';
```

### 2 . Barsi fakta yang sudah menunjuk versi lama
```sql
UPDATE fakta_penjualan f
SET    produk_key = baru.produk_key
FROM   dim_produk lama, dim_produk baru
WHERE  lama.produk_id = :produk_id AND lama.selesai_berlaku = :'tgl'
  AND  baru.produk_id = :produk_id AND baru.mulai_berlaku  = :'tgl'
  AND  f.produk_key = lama.produk_key
  AND  f.tanggal   >= :'tgl';

COMMIT;
```

### 3. Pemeriksaan setelah koreksi
```sql
-- Tidak boleh ada fakta di luar interval versi yang ditunjuknya (harus 0)
SELECT COUNT(*)
FROM   fakta_penjualan f
JOIN   dim_produk d ON d.produk_key = f.produk_key
WHERE  f.tanggal <  d.mulai_berlaku
   OR  f.tanggal >= d.selesai_berlaku;

-- Tiap produk hanya punya satu versi aktif (harus 0 baris)
SELECT produk_id FROM dim_produk
WHERE  baris_kini GROUP BY produk_id HAVING COUNT(*) > 1;
```

## 2 .Sebuah produk dihentikan penjualannya. Apakah barisnya dihapus dari dim_produk? Jelaskan akibatnya bagi laporan historis, dan usulkan penanganan yang lebih baik.

Merancang penanganan status produk dengan skema Type 2.
Tidak, barisnya tidak dihapus. Dimensi harus tetap memuat semua produk yang pernah muncul di fakta, selama fakta itu masih ada.

Akibat jika dihapus

Foreign key aktif tanpa CASCADE: DELETE ditolak karena fakta masih menunjuk baris itu.
Dengan ON DELETE CASCADE: baris fakta ikut terhapus. Seluruh riwayat penjualan produk itu hilang dan total penjualan historis menjadi lebih kecil dari kenyataan.
Tanpa foreign key atau dengan SET NULL: fakta menjadi yatim (orphan). INNER JOIN ke dimensi membuang barisnya diam-diam, sehingga laporan per kategori atau merek lebih rendah dari total sebenarnya. Dengan LEFT JOIN, nilainya muncul di baris NULL yang tidak bisa dijelaskan.
Laporan lama tidak bisa direproduksi. Pertanyaan seperti “produk apa saja yang terjual tahun lalu” atau perbandingan penjualan tahun ke tahun menghasilkan angka berbeda dari laporan yang sudah terbit.
Riwayat versi putus. Jika produk itu muncul lagi di staging, skrip pemuatan Anda (NOT EXISTS ... baris_kini) akan membuat versi 1 baru tanpa kaitan dengan sejarah lamanya.
Transaksi susulan gagal dipetakan. Retur atau koreksi yang masuk setelah tanggal penghentian tidak punya baris dimensi untuk ditunjuk.

*Penanganan yang lebih baik*
```sql
ALTER TABLE dim_produk
    ADD COLUMN status_produk TEXT NOT NULL DEFAULT 'Aktif'
    CHECK (status_produk IN ('Aktif', 'Dihentikan'));
```
Saat produk dihentikan pada tanggal :tgl_henti, tutup versi aktif lalu buka versi berstatus “Dihentikan”:

## 3. Anda menerapkan Type 1 pada nama_produk. Setahun kemudian seseorang bertanya mengapa laporan lama yang sudah dicetak memuat nama yang berbeda dari laporan hari ini. Jelaskan sebabnya, dan sebutkan kapan Type 1 sebaiknya tidak dipakai meskipun nilai lamanya keliru.


Type 1 menimpa nilai lama di tempat, pada semua versi produk itu. Dimensi hanya menyimpan nama yang berlaku sekarang, dan nama lama tidak tersimpan di mana pun. Laporan yang dicetak setahun lalu adalah potret keadaan saat itu: nama yang tercetak adalah nama yang ada di dimensi pada hari pencetakan. Laporan yang dijalankan hari ini membaca dimensi yang sudah dikoreksi.

Jadi perbedaannya bukan galat, melainkan konsekuensi langsung dari pilihan Type 1. Dua konsekuensinya:

Laporan lama tidak bisa direproduksi. Menjalankan ulang query yang sama untuk periode yang sama menghasilkan nama yang berbeda dari cetakan lama.
Tidak ada bukti perubahan. Tanpa catatan tambahan, tidak ada yang bisa menjawab kapan nama berubah, dari apa menjadi apa, siapa yang mengubah, dan mengapa. Pertanyaan seperti ini baru bisa dijawab bila ada jejak koreksi.

Angka penjualannya tetap sama. Yang berbeda hanya label.

Kapan Type 1 sebaiknya tidak dipakai meskipun nilai lamanya keliru

Laporan sudah terbit atau punya konsekuensi hukum dan audit: laporan keuangan, pajak, atau dokumen regulator. Yang dilaporkan dulu adalah fakta sejarah, dan auditor perlu melihat apa yang dikatakan laporan itu saat itu, termasuk kesalahannya.
Nilai itu sudah tercetak di dokumen eksternal, misalnya faktur, kontrak, atau katalog yang diterima pelanggan atau pemasok. Dimensi yang diam-diam berubah membuat data tidak bisa dicocokkan dengan dokumen yang sudah di tangan mereka.
Nilai keliru itu pernah dipakai untuk keputusan, misalnya produk dibeli atau dipromosikan berdasarkan nama atau deskripsi yang salah. Menghapus jejaknya menyulitkan penelusuran penyebab.
Sebenarnya bukan koreksi, tetapi perubahan nyata, seperti pergantian merek atau penamaan ulang produk. Itu peristiwa bisnis yang wajar dianalisis menurut waktu, sehingga lebih tepat Type 2.
Ada hasil turunan yang menyimpan nilai lama: agregat tersimpan, materialized view, kubus, atau ekspor ke sistem lain. Type 1 hanya memperbarui dimensi, sedangkan salinan lain bisa berbeda dan menimbulkan ketidakkonsistenan.

