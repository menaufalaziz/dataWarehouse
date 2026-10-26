# Accumalating-return
> by : Naufal Aziz Ferdian 124450116


# Accumulating Snapshot untuk Proses Retur

Skema ini ditulis untuk PostgreSQL. Dimensi `dim_produk`, `dim_toko`, dan `dim_pelanggan` diasumsikan sudah ada dengan kunci surrogate bertipe `INTEGER` (`produk_key`, `toko_key`, `pelanggan_key`). Kunci tanggal memakai format `YYYYMMDD` dalam bentuk `INTEGER`.

Proses retur yang dimodelkan memiliki lima tonggak:

| No | Tonggak | Arti |
|----|---------|------|
| 1 | Pengajuan | Pelanggan mengajukan retur |
| 2 | Persetujuan | Retur diputuskan: disetujui atau ditolak |
| 3 | Penerimaan barang | Barang retur tiba di toko atau gudang |
| 4 | Inspeksi | Pemeriksaan kondisi barang selesai |
| 5 | Penyelesaian | Refund dibayarkan atau barang pengganti dikirim |

---

## 1. Pernyataan Grain

**Satu baris mewakili satu item produk dalam satu pengajuan retur, sepanjang siklus hidupnya dari pengajuan sampai penyelesaian.**

Satu baris adalah satu *proses*, bukan satu *kejadian*. Persetujuan, penerimaan barang, inspeksi, dan penyelesaian untuk item yang sama tidak menambah baris. Peristiwa-peristiwa itu mengisi kolom pada baris yang sudah ada. Jumlah baris tabel ini sama dengan jumlah item retur yang pernah diajukan, bukan jumlah peristiwa retur.

Item dipilih sebagai tingkat baris, bukan satu pengajuan utuh, karena satu pengajuan bisa berisi beberapa produk yang diinspeksi dan dikembalikan dananya secara berbeda. Dengan grain ini, kunci alaminya adalah `(nomor_retur, nomor_baris)`.

---

## 2. DDL Lengkap

### 2.1 Dimensi tanggal dan baris "belum terjadi"

`dim_tanggal` memakai skrip yang sudah ada (kalender harian 2020-2029, 3.653 baris, kunci `YYYYMMDD`), sehingga tabelnya tidak dibuat ulang di sini. Kolomnya: `tanggal_key`, `tanggal`, `hari`, `nama_hari`, `minggu_ke`, `bulan`, `nama_bulan`, `kuartal`, `tahun`, `tahun_bulan`, `hari_ke_tahun`, `akhir_pekan`.

Satu tambahan diperlukan: baris khusus untuk tonggak yang belum tercapai.

```sql
-- Jalankan SESUDAH skrip dim_tanggal beserta kueri verifikasinya.
-- Kolom numerik diisi nilai netral; nama diisi 'Belum ada' agar muat
-- di VARCHAR(10) dan VARCHAR(12).
INSERT INTO dim_tanggal
    (tanggal_key, tanggal, hari, nama_hari, minggu_ke, bulan, nama_bulan,
     kuartal, tahun, tahun_bulan, hari_ke_tahun, akhir_pekan)
VALUES
    (99991231, DATE '9999-12-31', 31, 'Belum ada', 0, 12, 'Belum ada',
     4, 9999, 999912, 0, FALSE)
ON CONFLICT (tanggal_key) DO NOTHING;
```

Kunci tanggal pada tabel fakta tidak diisi `NULL` untuk tonggak yang belum tercapai. Kolom itu menunjuk baris `99991231` ("belum terjadi"). Alasannya, `JOIN` ke `dim_tanggal` tidak boleh menghilangkan baris proses yang masih berjalan. Dengan `NULL`, `INNER JOIN` akan membuang baris itu tanpa peringatan.

Tiga hal yang perlu diperhatikan:

- Kueri verifikasi pada skrip kalender mengharapkan 3.653 hari dan 10 tahun. Jalankan kueri itu sebelum baris `99991231` ditambahkan, atau tambahkan `WHERE tanggal_key <> 99991231`.
- Skrip kalender diawali `DROP TABLE IF EXISTS dim_tanggal CASCADE`. Perintah itu ikut menghapus view peran dan batasan kunci asing pada tabel fakta yang menunjuk `dim_tanggal`. Setelah skrip kalender dijalankan ulang, urutan yang benar adalah: kalender, baris `99991231`, view peran, lalu tabel fakta (atau penambahan ulang kunci asingnya).
- Laporan berdasarkan tahun atau tanggal harus mengecualikan `99991231`, yang berciri `tahun = 9999`.

### 2.2 View peran (role-playing) untuk `dim_tanggal`

Satu dimensi tanggal dipakai lima kali, sehingga setiap peran mendapat view sendiri dengan nama kolom yang tidak bentrok.

```sql
CREATE VIEW dim_tanggal_pengajuan AS
SELECT tanggal_key   AS tgl_pengajuan_key,
       tanggal       AS tgl_pengajuan,
       hari          AS hari_pengajuan,
       nama_hari     AS nama_hari_pengajuan,
       minggu_ke     AS minggu_ke_pengajuan,
       bulan         AS bulan_pengajuan,
       nama_bulan    AS nama_bulan_pengajuan,
       kuartal       AS kuartal_pengajuan,
       tahun         AS tahun_pengajuan,
       tahun_bulan   AS tahun_bulan_pengajuan,
       hari_ke_tahun AS hari_ke_tahun_pengajuan,
       akhir_pekan   AS akhir_pekan_pengajuan
FROM dim_tanggal;

CREATE VIEW dim_tanggal_persetujuan AS
SELECT tanggal_key   AS tgl_persetujuan_key,
       tanggal       AS tgl_persetujuan,
       hari          AS hari_persetujuan,
       nama_hari     AS nama_hari_persetujuan,
       minggu_ke     AS minggu_ke_persetujuan,
       bulan         AS bulan_persetujuan,
       nama_bulan    AS nama_bulan_persetujuan,
       kuartal       AS kuartal_persetujuan,
       tahun         AS tahun_persetujuan,
       tahun_bulan   AS tahun_bulan_persetujuan,
       hari_ke_tahun AS hari_ke_tahun_persetujuan,
       akhir_pekan   AS akhir_pekan_persetujuan
FROM dim_tanggal;

CREATE VIEW dim_tanggal_penerimaan AS
SELECT tanggal_key   AS tgl_penerimaan_key,
       tanggal       AS tgl_penerimaan,
       hari          AS hari_penerimaan,
       nama_hari     AS nama_hari_penerimaan,
       minggu_ke     AS minggu_ke_penerimaan,
       bulan         AS bulan_penerimaan,
       nama_bulan    AS nama_bulan_penerimaan,
       kuartal       AS kuartal_penerimaan,
       tahun         AS tahun_penerimaan,
       tahun_bulan   AS tahun_bulan_penerimaan,
       hari_ke_tahun AS hari_ke_tahun_penerimaan,
       akhir_pekan   AS akhir_pekan_penerimaan
FROM dim_tanggal;

CREATE VIEW dim_tanggal_inspeksi AS
SELECT tanggal_key   AS tgl_inspeksi_key,
       tanggal       AS tgl_inspeksi,
       hari          AS hari_inspeksi,
       nama_hari     AS nama_hari_inspeksi,
       minggu_ke     AS minggu_ke_inspeksi,
       bulan         AS bulan_inspeksi,
       nama_bulan    AS nama_bulan_inspeksi,
       kuartal       AS kuartal_inspeksi,
       tahun         AS tahun_inspeksi,
       tahun_bulan   AS tahun_bulan_inspeksi,
       hari_ke_tahun AS hari_ke_tahun_inspeksi,
       akhir_pekan   AS akhir_pekan_inspeksi
FROM dim_tanggal;

CREATE VIEW dim_tanggal_penyelesaian AS
SELECT tanggal_key   AS tgl_penyelesaian_key,
       tanggal       AS tgl_penyelesaian,
       hari          AS hari_penyelesaian,
       nama_hari     AS nama_hari_penyelesaian,
       minggu_ke     AS minggu_ke_penyelesaian,
       bulan         AS bulan_penyelesaian,
       nama_bulan    AS nama_bulan_penyelesaian,
       kuartal       AS kuartal_penyelesaian,
       tahun         AS tahun_penyelesaian,
       tahun_bulan   AS tahun_bulan_penyelesaian,
       hari_ke_tahun AS hari_ke_tahun_penyelesaian,
       akhir_pekan   AS akhir_pekan_penyelesaian
FROM dim_tanggal;
```

PostgreSQL tidak mengizinkan `FOREIGN KEY` menunjuk ke view. Karena itu, batasan integritas pada tabel fakta merujuk ke tabel dasar `dim_tanggal(tanggal_key)`, sedangkan view peran dipakai pada kueri dan lapisan semantik. Kedua pihak memakai kolom kunci yang sama, sehingga hasilnya ekuivalen dengan "menunjuk lewat view peran".

### 2.3 Dimensi pendukung baru

```sql
CREATE TABLE dim_alasan_retur (
    alasan_retur_key SMALLINT    PRIMARY KEY,
    kode_alasan      VARCHAR(20) NOT NULL UNIQUE,
    nama_alasan      VARCHAR(60) NOT NULL
);

-- Status proses adalah atribut dimensi, bukan measure (lihat bagian 4).
CREATE TABLE dim_status_retur (
    status_retur_key SMALLINT    PRIMARY KEY,
    kode_status      VARCHAR(20) NOT NULL UNIQUE,
    nama_status      VARCHAR(50) NOT NULL,
    tahap_urut       SMALLINT    NOT NULL,
    sudah_final      BOOLEAN     NOT NULL
);

INSERT INTO dim_status_retur VALUES
 (1, 'DIAJUKAN',   'Diajukan, menunggu keputusan',        1, FALSE),
 (2, 'DISETUJUI',  'Disetujui, menunggu barang',          2, FALSE),
 (3, 'DITOLAK',    'Ditolak',                             2, TRUE),
 (4, 'DITERIMA',   'Barang diterima, menunggu inspeksi',  3, FALSE),
 (5, 'DIINSPEKSI', 'Selesai inspeksi, menunggu refund',   4, FALSE),
 (6, 'SELESAI',    'Refund dibayarkan',                   5, TRUE);
```

### 2.4 Tabel fakta accumulating snapshot

```sql
CREATE TABLE fakta_retur_akumulasi (
    retur_akumulasi_key   BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    -- dimensi degenerate (kunci alami proses)
    nomor_retur           VARCHAR(20) NOT NULL,
    nomor_baris           SMALLINT    NOT NULL,
    nomor_transaksi_asal  VARCHAR(20) NOT NULL,   -- penjualan yang diretur

    -- dimensi
    produk_key            INTEGER  NOT NULL REFERENCES dim_produk(produk_key),
    toko_key              INTEGER  NOT NULL REFERENCES dim_toko(toko_key),
    pelanggan_key         INTEGER  NOT NULL REFERENCES dim_pelanggan(pelanggan_key),
    alasan_retur_key      SMALLINT NOT NULL REFERENCES dim_alasan_retur(alasan_retur_key),
    status_retur_key      SMALLINT NOT NULL REFERENCES dim_status_retur(status_retur_key),

    -- satu kunci tanggal per tonggak (peran: lihat view dim_tanggal_*)
    tgl_pengajuan_key     INTEGER NOT NULL REFERENCES dim_tanggal(tanggal_key),
    tgl_persetujuan_key   INTEGER NOT NULL DEFAULT 99991231 REFERENCES dim_tanggal(tanggal_key),
    tgl_penerimaan_key    INTEGER NOT NULL DEFAULT 99991231 REFERENCES dim_tanggal(tanggal_key),
    tgl_inspeksi_key      INTEGER NOT NULL DEFAULT 99991231 REFERENCES dim_tanggal(tanggal_key),
    tgl_penyelesaian_key  INTEGER NOT NULL DEFAULT 99991231 REFERENCES dim_tanggal(tanggal_key),

    -- measure aditif (terisi bertahap; NULL = belum diketahui)
    jumlah_diajukan       NUMERIC(12,2) NOT NULL,   -- diketahui sejak tonggak 1
    nilai_klaim           NUMERIC(18,2) NOT NULL,   -- diketahui sejak tonggak 1
    jumlah_diterima       NUMERIC(12,2),            -- terisi di tonggak 3
    jumlah_lolos_inspeksi NUMERIC(12,2),            -- terisi di tonggak 4
    nilai_refund          NUMERIC(18,2),            -- terisi di tonggak 5

    -- measure lag dalam hari (NULL = tonggak belum tercapai)
    lag_pengajuan_persetujuan   SMALLINT,
    lag_persetujuan_penerimaan  SMALLINT,
    lag_penerimaan_inspeksi     SMALLINT,
    lag_inspeksi_penyelesaian   SMALLINT,
    lag_total                   SMALLINT,           -- pengajuan sampai penyelesaian

    diperbarui_pada       TIMESTAMPTZ NOT NULL DEFAULT now(),

    CONSTRAINT uq_retur_item UNIQUE (nomor_retur, nomor_baris),
    CONSTRAINT ck_pengajuan_tercapai CHECK (tgl_pengajuan_key <> 99991231),
    CONSTRAINT ck_lag_tidak_negatif CHECK (
        COALESCE(lag_pengajuan_persetujuan, 0)  >= 0 AND
        COALESCE(lag_persetujuan_penerimaan, 0) >= 0 AND
        COALESCE(lag_penerimaan_inspeksi, 0)    >= 0 AND
        COALESCE(lag_inspeksi_penyelesaian, 0)  >= 0 AND
        COALESCE(lag_total, 0)                  >= 0)
);

CREATE INDEX ix_retur_status ON fakta_retur_akumulasi (status_retur_key);
CREATE INDEX ix_retur_pengajuan ON fakta_retur_akumulasi (tgl_pengajuan_key);
```

Kunci alami `(nomor_retur, nomor_baris)` bersifat `UNIQUE` karena pembaruan akan mencari baris lewat kunci ini setiap kali ada tonggak baru.

---

## 3. Measure Lag Antar-Tonggak

Lag dihitung dalam hari kalender sebagai selisih tanggal dua tonggak yang berurutan. Karena tipe `DATE` di PostgreSQL menghasilkan bilangan bulat saat dikurangkan, hasilnya langsung berupa hari.

| Measure | Rumus | Syarat terisi |
|---------|-------|---------------|
| `lag_pengajuan_persetujuan` | `tgl_persetujuan - tgl_pengajuan` | tonggak 2 tercapai |
| `lag_persetujuan_penerimaan` | `tgl_penerimaan - tgl_persetujuan` | tonggak 2 dan 3 tercapai |
| `lag_penerimaan_inspeksi` | `tgl_inspeksi - tgl_penerimaan` | tonggak 3 dan 4 tercapai |
| `lag_inspeksi_penyelesaian` | `tgl_penyelesaian - tgl_inspeksi` | tonggak 4 dan 5 tercapai |
| `lag_total` | `tgl_penyelesaian - tgl_pengajuan` | tonggak 5 tercapai |

Syarat terisi berarti: jika salah satu dari kedua tonggak masih berkunci `99991231`, lag diisi `NULL`.

```sql
UPDATE fakta_retur_akumulasi f
SET lag_pengajuan_persetujuan =
        CASE WHEN f.tgl_persetujuan_key <> 99991231
             THEN d2.tgl_persetujuan - d1.tgl_pengajuan END,
    lag_persetujuan_penerimaan =
        CASE WHEN f.tgl_persetujuan_key <> 99991231
              AND f.tgl_penerimaan_key  <> 99991231
             THEN d3.tgl_penerimaan - d2.tgl_persetujuan END,
    lag_penerimaan_inspeksi =
        CASE WHEN f.tgl_penerimaan_key <> 99991231
              AND f.tgl_inspeksi_key   <> 99991231
             THEN d4.tgl_inspeksi - d3.tgl_penerimaan END,
    lag_inspeksi_penyelesaian =
        CASE WHEN f.tgl_inspeksi_key     <> 99991231
              AND f.tgl_penyelesaian_key <> 99991231
             THEN d5.tgl_penyelesaian - d4.tgl_inspeksi END,
    lag_total =
        CASE WHEN f.tgl_penyelesaian_key <> 99991231
             THEN d5.tgl_penyelesaian - d1.tgl_pengajuan END
FROM dim_tanggal_pengajuan   d1,
     dim_tanggal_persetujuan d2,
     dim_tanggal_penerimaan  d3,
     dim_tanggal_inspeksi    d4,
     dim_tanggal_penyelesaian d5
WHERE d1.tgl_pengajuan_key    = f.tgl_pengajuan_key
  AND d2.tgl_persetujuan_key  = f.tgl_persetujuan_key
  AND d3.tgl_penerimaan_key   = f.tgl_penerimaan_key
  AND d4.tgl_inspeksi_key     = f.tgl_inspeksi_key
  AND d5.tgl_penyelesaian_key = f.tgl_penyelesaian_key
  AND f.diperbarui_pada >= :waktu_mulai_batch;   -- hanya baris yang tersentuh batch ini
```

Catatan penggunaan:

- Lag bersifat aditif sebagai jumlah hari. Rata-ratanya tidak disimpan, melainkan dihitung dengan `AVG(lag_total)`, atau `SUM(lag_total) / COUNT(lag_total)` untuk menggabungkan beberapa kelompok dengan benar.
- `lag_total` sama dengan jumlah keempat lag antar-tonggak hanya jika semua tonggak tercapai. Baris yang melewati sebuah tonggak perlu ditangani dalam aturan bisnis, bukan dipaksa sama.
- Lag bernilai `0` itu sah dan berarti dua tonggak terjadi pada hari yang sama.

---

## 4. Measure yang Tidak Boleh Disimpan

Inti prinsipnya: yang disimpan di tabel fakta hanyalah angka yang bisa dijumlahkan dan dikelompokkan ulang tanpa merusak maknanya. Segala sesuatu yang bisa diturunkan, yang berubah, atau yang tidak aditif tidak ditempatkan sebagai measure.

### 4.1 Rasio dan persentase

**Tidak boleh disimpan:** `persen_refund` (`nilai_refund / nilai_klaim`), `tingkat_penerimaan` (`jumlah_diterima / jumlah_diajukan`), `persen_lolos_inspeksi`, dan rata-rata lag per baris.

**Alasan:** rasio tidak aditif. Rata-rata dari rasio berbeda dari rasio dari jumlah, dan hasil yang benar bergantung pada kelompok yang sedang dilihat.

Contoh: dua item retur.

| Item | `nilai_klaim` | `nilai_refund` | Persen refund |
|------|---------------|----------------|---------------|
| A | 100 | 50 | 50% |
| B | 400 | 10 | 2,5% |

- Rata-rata dari kolom persen yang tersimpan: (50 + 2,5) / 2 = **26,25%**.
- Rasio dari jumlah: (50 + 10) / (100 + 400) = **12%**.

Angka yang benar adalah 12%, dan nilainya hanya bisa dihitung bila pembilang dan penyebut tersimpan terpisah. Maka yang disimpan adalah komponen aditifnya (`nilai_refund`, `nilai_klaim`, `jumlah_diterima`, `jumlah_diajukan`), dan rasio dihitung pada saat kueri:

```sql
SELECT SUM(nilai_refund) / NULLIF(SUM(nilai_klaim), 0) AS persen_refund
FROM fakta_retur_akumulasi;
```

`NULLIF` mencegah pembagian dengan nol. Penyimpanan rasio juga membuat nilainya menjadi basi setiap kali pembilang atau penyebutnya diperbarui, sehingga perlu dihitung ulang terus-menerus.

### 4.2 Status proses

**Tidak boleh disimpan sebagai measure:** kolom seperti `status_retur` atau `sudah_selesai` yang berisi teks atau penanda 0/1 berubah-ubah.

**Alasan:**

- Status adalah *deskripsi* kondisi proses, bukan jumlah yang bisa diukur. Menjumlahkan atau merata-ratakan status tidak bermakna.
- Nilainya berubah sepanjang proses (`DIAJUKAN` lalu `DISETUJUI`, dan seterusnya). Measure semestinya menyatakan fakta numerik yang tidak lagi diutak-atik oleh makna bisnisnya.
- Ia berperan sebagai pengelompok dan penyaring ("berapa retur yang masih menunggu inspeksi?"), dan itu adalah tugas atribut dimensi.

Maka status ditempatkan di `dim_status_retur`, dan tabel fakta hanya menyimpan `status_retur_key`. Pertanyaan "berapa retur per status" dijawab dengan `COUNT(*)` yang dikelompokkan menurut dimensi tersebut. Kunci ini diperbarui di tempat setiap ada tonggak baru (lihat bagian 5).

Status juga bisa diturunkan dari tonggak mana yang sudah terisi, sehingga ia redundan sebagai measure. Dimensi status tetap dipertahankan karena memberi label yang mudah dibaca, urutan tahap, dan penanda `sudah_final`.

Atribut lain yang bersifat deskriptif, seperti alasan retur, juga masuk dimensi (`dim_alasan_retur`), bukan kolom teks di tabel fakta.

### 4.3 Lag yang belum dapat dihitung

**Keputusan:** kolom lag diisi **`NULL`**. Tidak diisi nol dan tidak diisi nilai penjaga (misalnya `-1` atau `9999`).

**Alasan:** `NULL` berarti "belum diketahui", dan fungsi agregat standar sudah memperlakukannya dengan benar.

Misalkan empat baris memiliki `lag_total` berikut, dengan dua baris belum selesai:

| Cara pengisian | Isi kolom | `AVG` | Masalah |
|----------------|-----------|-------|---------|
| `NULL` | 2, 4, NULL, NULL | **3,0** | Tidak ada. Hanya proses yang selesai yang dihitung. |
| Nol | 2, 4, 0, 0 | 1,5 | Nol berarti proses selesai pada hari yang sama. Proses yang belum selesai tampak sangat cepat. |
| Penjaga `-1` | 2, 4, -1, -1 | 1,0 | `AVG`, `SUM`, dan `MIN` tercemar nilai fiktif. |
| Penjaga `9999` | 2, 4, 9999, 9999 | 5001,5 | `AVG` dan `MAX` meledak. |

Nol tidak boleh dipakai karena nol adalah nilai yang sah (kedua tonggak terjadi di hari yang sama). Nilai penjaga memaksa setiap kueri mengingat untuk menyaringnya, dan satu lupa saja menghasilkan angka yang salah tanpa pesan galat.

Perlu dicatat beberapa hal:

- `COUNT(lag_total)` menghitung hanya proses yang sudah selesai, sedangkan `COUNT(*)` menghitung semua proses. Selisihnya adalah jumlah proses yang masih berjalan, dan angka ini sebaiknya selalu ditampilkan di samping rata-rata lag.
- Rata-rata lag dari proses yang sudah selesai cenderung terlalu optimistis, karena proses yang lambat belum masuk hitungan. Laporan perlu menyertakan jumlah proses terbuka.
- Operasi aritmetika yang melibatkan `NULL` menghasilkan `NULL`. Untuk tampilan laporan, `COALESCE` dipakai di lapisan penyajian saja, tidak di tabel.
- `NULL` tidak membedakan "belum terjadi" dari "tidak akan terjadi" (misalnya retur ditolak, sehingga tonggak 3 sampai 5 tidak akan pernah tercapai). Pembedanya adalah `status_retur_key`: baris berstatus `DITOLAK` (`sudah_final = TRUE`) tidak akan terisi lagi.

**Kunci tanggal berbeda dari measure.** Kunci tanggal tonggak yang belum tercapai memakai baris khusus `99991231`, bukan `NULL`, karena kunci asing dipakai untuk `JOIN` dan `NULL` akan menghilangkan baris pada `INNER JOIN`. Aturan "belum diketahui = `NULL`" berlaku untuk measure, sedangkan aturan "selalu ada baris dimensi" berlaku untuk kunci.

### 4.4 Yang juga tidak disimpan

- **Umur proses berjalan** ("sudah berapa hari sejak pengajuan"). Nilainya bergantung pada tanggal kueri dan basi setiap hari. Hitung saat kueri: `CURRENT_DATE - d.tgl_pengajuan`.
- **Penghitung `jumlah_retur = 1`.** Jumlah proses cukup dihitung dengan `COUNT(*)` karena grain-nya satu baris per proses.

---

## 5. Pembaruan Baris dan Perbedaannya dengan Transaction Fact

### 5.1 Cara baris diperbarui

Baris dibuat satu kali, yaitu saat pengajuan, lalu diperbarui di tempat setiap kali tonggak baru tercapai.

**Langkah 1: pengajuan menyisipkan baris.** Tonggak lain berkunci `99991231`, measure yang belum diketahui `NULL`, lag `NULL`, dan status `DIAJUKAN`.

```sql
INSERT INTO fakta_retur_akumulasi
    (nomor_retur, nomor_baris, nomor_transaksi_asal, produk_key, toko_key,
     pelanggan_key, alasan_retur_key, status_retur_key,
     tgl_pengajuan_key, jumlah_diajukan, nilai_klaim)
SELECT s.nomor_retur, s.nomor_baris, s.nomor_transaksi_asal, s.produk_key,
       s.toko_key, s.pelanggan_key, s.alasan_retur_key, 1,
       s.tanggal_key, s.jumlah_diajukan, s.nilai_klaim
FROM stg_retur_pengajuan s            -- kunci surrogate sudah ditentukan lewat lookup
ON CONFLICT (nomor_retur, nomor_baris) DO NOTHING;
```

**Langkah 2: tiap tonggak berikutnya memperbarui baris yang sama.** Contoh untuk persetujuan; penerimaan, inspeksi, dan penyelesaian memakai pola yang sama dengan kolom masing-masing.

```sql
UPDATE fakta_retur_akumulasi f
SET tgl_persetujuan_key = s.tanggal_key,
    status_retur_key    = CASE WHEN s.disetujui THEN 2 ELSE 3 END,
    diperbarui_pada     = now()
FROM stg_retur_persetujuan s
WHERE f.nomor_retur = s.nomor_retur
  AND f.nomor_baris = s.nomor_baris
  AND f.tgl_persetujuan_key = 99991231;   -- hanya mengisi tonggak yang belum tercapai
```

Pada tonggak penerimaan, pembaruan juga mengisi `jumlah_diterima` dan status `DITERIMA`. Pada inspeksi terisi `jumlah_lolos_inspeksi` dan status `DIINSPEKSI`. Pada penyelesaian terisi `nilai_refund` dan status `SELESAI`.

**Langkah 3: hitung ulang lag** untuk baris yang tersentuh batch ini memakai pernyataan `UPDATE` pada bagian 3.

Syarat `f.tgl_..._key = 99991231` membuat pemuatan **idempoten**: menjalankan batch yang sama dua kali tidak menimpa tonggak yang sudah terisi. Karena peristiwa bisa tiba tidak berurutan, setiap langkah hanya bergantung pada kunci alami, bukan pada urutan kedatangan.

### 5.2 Contoh perjalanan satu baris

Item `RT-0001`, baris 1:

| Setelah pemuatan | Status | Tonggak terisi | `nilai_refund` | `lag_total` |
|------------------|--------|----------------|----------------|-------------|
| Pengajuan (11 Jul) | DIAJUKAN | pengajuan | NULL | NULL |
| Penerimaan barang (16 Jul) | DITERIMA | pengajuan, persetujuan (12 Jul), penerimaan | NULL | NULL |
| Penyelesaian (20 Jul) | SELESAI | kelima tonggak | terisi | 9 |

Pada tiap tahap hanya satu baris yang ada, dan isinya berubah.

### 5.3 Perbedaan dengan transaction fact

| Aspek | Transaction fact | Accumulating snapshot |
|-------|------------------|----------------------|
| Grain | Satu baris per kejadian | Satu baris per proses |
| Pemuatan | Hanya `INSERT`; baris tidak pernah diubah | `INSERT` saat proses dimulai, lalu `UPDATE` berulang |
| Jumlah baris | Bertambah setiap ada kejadian | Bertambah hanya ketika proses baru dimulai |
| Kunci tanggal | Satu | Satu per tonggak, memakai baris "belum terjadi" untuk yang belum tercapai |
| Measure | Terisi lengkap saat baris dibuat | Terisi bertahap; `NULL` sebelum tonggaknya tercapai |
| Measure lag | Tidak lazim | Inti tabel ini |
| Status | Tidak ada | `status_retur_key` ikut diperbarui |
| Riwayat | Seluruh kejadian tersimpan | Hanya kondisi terkini; keadaan sebelumnya tertimpa |
| Pertanyaan khas | "Berapa retur diajukan hari ini?" | "Berapa lama retur melewati tiap tahap, dan di tahap mana retur menumpuk?" |

Akibat pembaruan di tempat: tabel ini tidak bisa menjawab "berapa retur yang berstatus `DISETUJUI` pada hari Selasa lalu" karena status lama sudah tertimpa. Pertanyaan semacam itu dijawab dengan transaction fact retur (satu baris per peristiwa) atau periodic snapshot yang melengkapi tabel ini. Karena baris diperbarui terus-menerus, indeks pada kunci alami dan jendela pemuatan yang terbatas pada baris yang tersentuh batch menjadi penting agar pembaruan tetap murah.