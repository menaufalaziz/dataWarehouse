# Dua Chart Tambahan

| Komponen | Isi |
|---|---|
| Nama | Naufal Aziz Ferdian |
| NIM | 124450116 |
| Kelas | RC |
| Tanggal | 25 November 2026 |

*(Catatan: Dataset yang digunakan adalah dataset kecil sesuai arahan dosen, sehingga angka absolutnya berbeda dari panduan).*

---

## Chart Tambahan 1: Penjualan Kategori di Lampung (Q3 vs Q4 2025)

**Pertanyaan bisnis Modul 1 yang dijawab:** "Kategori produk mana yang kontribusi penjualannya turun lebih dari 10 persen di Provinsi Lampung pada kuartal terakhir 2025 dibandingkan kuartal sebelumnya?"

**Query / dataset yang menopangnya:**

```sql
-- @dw
SELECT COALESCE(dp.kategori, '(tanpa kategori)') AS kategori,
       CASE WHEN dt.tahun_bulan BETWEEN 202510 AND 202512 THEN 'Q4_2025'
            WHEN dt.tahun_bulan BETWEEN 202507 AND 202509 THEN 'Q3_2025' END AS kuartal,
       SUM(f.subtotal) AS nilai_penjualan
FROM gudang.fakta_penjualan f
JOIN gudang.dim_tanggal dt ON dt.tanggal_key = f.tanggal_key
JOIN gudang.dim_toko dtk ON dtk.toko_key = f.toko_key
JOIN gudang.dim_produk dp ON dp.produk_key = f.produk_key
WHERE dtk.provinsi = 'Lampung' AND (dt.tahun_bulan BETWEEN 202507 AND 202512)
GROUP BY 1, 2 ORDER BY 1, 2;
```

**Tabel angka:**

| kategori | Q3_2025 | Q4_2025 | perubahan (%) |
|---|---:|---:|---:|
| (tanpa kategori) | 2.433.580,41 | 1.897.903,75 | -22,0% |
| Elektronik | 58.334.020,92 | 49.757.037,03 | -14,7% |
| Makanan | 184.102.522,48 | 171.042.467,48 | -7,1% |
| Minuman | 117.286.684,73 | 103.192.604,16 | -12,0% |
| Perawatan Diri | 107.173.006,47 | 115.709.369,33 | +8,0% |
| Rumah Tangga | 117.931.652,80 | 120.367.244,98 | +2,1% |

**Alasan pemilihan jenis chart:** Grouped bar chart dipilih untuk membandingkan dua nilai diskret (Q3 dan Q4) secara berdampingan untuk setiap kategori.

**Tafsiran (3 kalimat):**

1. Terlihat bahwa kategori (tanpa kategori), Elektronik, dan Minuman mengalami penurunan lebih dari 10% dari Q3 ke Q4 2025, sedangkan Perawatan Diri dan Rumah Tangga justru naik.
2. Penyebab penurunan ini belum dapat dipastikan; bisa jadi karena faktor promosi, musim, atau faktor eksternal lainnya.
3. Disarankan meninjau strategi promosi akhir tahun, terutama untuk kategori yang turun signifikan seperti Elektronik.

**Satu hal yang tidak dapat disimpulkan:** Chart ini tidak bisa membuktikan penyebab penurunan. Selain itu, `fakta_cakupan_promosi` hanya memuat promosi yang mulai pada 2024 (Modul 4 C.2), sehingga data promosi 2025 tidak tersedia di gudang. Tanpa pembanding antarkuartal pada 2024, penurunan ini bisa jadi hanya fluktuasi musiman.

---

## Chart Tambahan 2: Nilai Diskon Terbesar per Produk (2025)

**Pertanyaan bisnis Modul 1 yang dijawab:** "Sepuluh produk mana yang nilai diskonnya terbesar tetapi margin rupiahnya terendah pada tahun 2025, dan di tipe toko mana produk itu terjual?" (Catatan: karena atribut `harga_pokok` tidak dibawa ke fact table, analisis dibatasi pada diskon dan penjualan).

**Query / dataset yang menopangnya:**

```sql
-- @dw
WITH Agregat AS (
    SELECT dp.nama_produk, SUM(f.diskon) AS total_diskon, SUM(f.subtotal) AS total_penjualan
    FROM gudang.fakta_penjualan f
    JOIN gudang.dim_produk dp ON dp.produk_key = f.produk_key
    JOIN gudang.dim_tanggal dt ON dt.tanggal_key = f.tanggal_key
    WHERE dt.tahun = 2025
    GROUP BY dp.nama_produk
)
SELECT nama_produk, total_diskon, total_penjualan
FROM Agregat ORDER BY total_diskon DESC LIMIT 10;
```

**Tabel angka:**

| nama_produk | total_diskon | total_penjualan |
|---|---:|---:|
| Itaque Iusto 500ml | 419.345,50 | 3.916.494,48 |
| Dolore Libero 250g | 407.056,38 | 4.134.831,37 |
| Possimus Facilis 500ml | 377.256,23 | 3.612.227,08 |
| Culpa Pariatur refill | 375.750,73 | 3.381.756,59 |
| Adipisci Impedit isi 12 | 375.591,00 | 3.770.755,26 |
| Iusto Excepturi 1kg | 374.288,23 | 4.234.102,34 |
| Laboriosam Aliquam isi 12 | 373.039,81 | 3.357.358,31 |
| Provident Voluptatum 1kg | 368.475,92 | 3.316.283,32 |
| Necessitatibus Adipisci 1kg | 366.920,75 | 3.302.286,73 |
| Repellat Vero 250g | 365.025,64 | 4.914.254,36 |

**Alasan pemilihan jenis chart:** Horizontal bar chart dipilih karena nama produk cenderung panjang dan mudah dibaca dari kiri ke kanan, serta membandingkan dua metrik (diskon dan penjualan) secara berdampingan.

**Tafsiran (3 kalimat):**

1. Sepuluh produk dengan total diskon terbesar juga memiliki total penjualan yang tinggi (di atas Rp3,3 juta).
2. Namun, kesimpulan "diskon mendorong penjualan" tidak valid, karena diskon dibatasi oleh kuantitas × harga (`ck_diskon_wajar`), sehingga produk yang penjualannya besar secara otomatis memiliki total diskon besar.
3. Disarankan untuk menghitung tingkat diskon (`SUM(diskon) / SUM(kuantitas × harga_satuan)`) agar efektivitas diskon dapat diukur dengan adil.

**Satu hal yang tidak dapat disimpulkan:** Chart ini tidak dapat menyimpulkan efektivitas diskon terhadap penjualan (hanya korelasi). Pertanyaan "di tipe toko mana" juga tidak terjawab karena query saat ini belum melakukan `JOIN` ke `dim_toko` dan belum mengelompokkan berdasarkan tipe toko. Margin juga tidak bisa dihitung karena `harga_pokok` tidak dibawa dari sumber ke fact table.

---

## Lampiran

![Grafik Penjualan Kategori Lampung Q3 vs Q4](chart-tambahan-1.png)

![Grafik 10 Produk dengan Diskon Terbesar](chart-tambahan-2.png)
