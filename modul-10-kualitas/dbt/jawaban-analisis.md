# jawaban-analisis.md

## Identitas

- Nama: Hasan Nur Ramadhan
- NIM: 124450013
- Kelas: Pergudangan Data
- Tanggal: 16 Oktober 2026

## Jawaban

### 1. Mengganti `ref` dengan Nama Tabel Langsung

**Yang diperoleh:** Model dapat dijalankan secara mandiri dengan perintah seperti `dbt run --select fct_penjualan` tanpa perlu memastikan model hulunya sudah terbangun terlebih dahulu di sesi yang sama. Ini terasa praktis saat sedang mengembangkan satu model secara terisolasi.

**Yang hilang:**

- Ketergantungan hilang dari graf. dbt tidak lagi tahu bahwa `fct_penjualan` bergantung pada `dim_produk`, sehingga perintah seperti `dbt build --select stg_produk+` tidak akan membangun ulang `fct_penjualan` meski seharusnya terdampak.
- Lineage menjadi bohong. Siapa pun yang membaca graf akan menyimpulkan bahwa `fct_penjualan` tidak bergantung pada `dim_produk`, padahal SQL-nya tetap membaca tabel tersebut.
- Portabilitas rusak. Di lingkungan baru atau saat schema target berubah nama, referensi nama tabel langsung akan gagal tanpa pesan yang jelas tentang penyebabnya.
- Urutan build tidak lagi terjamin. Jika `dim_produk` belum ada saat `fct_penjualan` dibangun di pipeline CI/CD, build gagal dengan pesan error yang membingungkan.

**Pendirian:** Keuntungan yang diperoleh tidak sebanding dengan yang hilang. Kemudahan menjalankan satu model secara mandiri bisa dicapai dengan cara lain, misalnya `dbt run --select dim_produk fct_penjualan` untuk membangun keduanya sekaligus. Mengganti `ref` dengan nama tabel langsung menghasilkan graf yang bohong, dan graf yang bohong lebih berbahaya daripada tidak ada graf sama sekali karena memberikan rasa aman yang palsu. Aturan `ref` di dbt bersifat wajib, bukan pilihan gaya.

### 2. Uji `relationships` Lulus tetapi Baris Unknown Besar

**Apakah data sehat?** Bisa sehat, bisa tidak — tergantung dari mana baris unknown itu berasal. Kedua kondisi (uji lulus dan baris unknown besar) tidak bertentangan.

**Mengapa tidak bertentangan:** Uji `relationships` memeriksa satu hal: apakah setiap nilai `produk_key` di `fct_penjualan` ada di `dim_produk`. Baris unknown berkunci `-1` memang ada di `dim_produk` (sengaja ditambahkan sebagai baris unknown), sehingga uji lulus. Uji ini tidak peduli berapa banyak baris yang menunjuk ke `-1` — ia hanya memastikan bahwa `-1` itu ada sebagai kunci yang valid di dimensi.

Artinya, data bisa dalam kondisi berikut sekaligus:

- Tidak ada orphan key (uji `relationships` lulus)
- Banyak produk pada transaksi tidak dikenali (baris unknown besar)

**Uji tambahan yang perlu ditulis:**

```yaml
models:
  - name: fct_penjualan
    columns:
      - name: produk_key
        tests:
          - relationships:
              to: ref('dim_produk')
              field: produk_key
          - accepted_values:
              values: [-1]
              quote: false
              config:
                severity: warn
                where: "produk_key = -1"
```

Atau lebih tepat, tulis custom test yang memeriksa proporsi baris unknown:

```sql
-- tests/unknown_produk_threshold.sql
SELECT COUNT(*) AS baris_unknown
FROM   {{ ref('fct_penjualan') }}
WHERE  produk_key = -1
HAVING COUNT(*) > (
    SELECT COUNT(*) * 0.05
    FROM   {{ ref('fct_penjualan') }}
)
```

Test ini gagal bila lebih dari 5% baris fakta tidak dikenali produknya — ambang yang perlu disepakati bersama tim berdasarkan konteks bisnis.

### 3. Pengetahuan yang Tidak Akan Muncul di Dokumentasi dbt

**Jenis pengetahuan:** Sejarah keputusan desain — mengapa sebuah aturan bisnis ditulis seperti itu, bukan hanya apa yang dilakukannya.

Contoh konkret dari proyek NusaMart: kolom `baris_dibaca` di `dim_audit` menjumlahkan seluruh tahap pipeline dari sumber yang berbeda (produk diekstrak, pelanggan diidentifikasi, baris penjualan dimuat) sehingga nilainya tidak bisa dibandingkan langsung antarkolom. Deskripsi model di `schema.yml` bisa menjelaskan *apa* kolom itu, tetapi tidak akan pernah menjelaskan *mengapa* keputusan desain itu diambil, *siapa* yang menyepakatinya, dan *trade-off* apa yang dipertimbangkan saat itu.

Pengetahuan serupa yang tidak akan muncul:

- Alasan suatu sumber data tidak dipercaya untuk periode tertentu
- Kesepakatan bisnis tentang ambang kualitas data
- Riwayat insiden: pipeline versi mana yang pernah menghasilkan data cacat dan batch mana yang terdampak

**Di mana seharusnya disimpan:** Di ADR (Architecture Decision Record) yang diversikan bersama kode, misalnya sebagai berkas `docs/decisions/` di repositori proyek. Riwayat insiden pipeline disimpan di tabel audit seperti `gudang.audit_muat` yang dapat dikueri, bukan hanya di dokumen yang bisa basi.
