# Laporan Praktikum Modul 08

## Identitas

- **Nama:**
- **NIM:**
- **Kelas:**
- **Tanggal:**

## Tujuan

Menjawab tiga pertanyaan pre-lab Modul 08 — dbt Core: Transformasi, Dokumentasi, dan Lineage:

a. Bagaimana urutan pemuatan dijamin di `pipeline.py` Modul 7 agar dimensi selalu dimuat sebelum fakta?

b. Bila seorang rekan menambah model baru yang bergantung pada model saya, bagaimana ia mengetahui urutan yang benar?

c. Sebutkan satu pertanyaan tentang data yang tidak dapat dijawab dengan membaca kode SQL saja.

## Lingkungan Praktikum

- **Mata kuliah:** Pergudangan Data (SD25-31007)
- **Modul:** 08 — dbt Core
- **Perangkat:** dbt Core 1.11, PostgreSQL 17 (port 5434), DSWorkbench
- **Dataset:** Staging NusaMart hasil pipeline ETL Modul 7
- **Direktori proyek:** `modul-08-dbt/`

## Langkah dan Hasil

### a. Urutan Pemuatan di `pipeline.py`

Pada Modul 7, urutan eksekusi fungsi di dalam `pipeline.py` ditulis secara eksplisit: fungsi pemuatan dimensi (`load_dim_produk`, `load_dim_toko`) dipanggil lebih dulu sebelum `load_fakta_penjualan`. Urutan itu dijamin oleh urutan baris kode Python, bukan oleh mekanisme deklaratif.

Siapa pun yang membaca atau memodifikasi file tersebut harus memahami konteks secara manual — tidak ada yang mendeklarasikan bahwa fakta *bergantung* pada dimensi; yang ada hanyalah fakta bahwa dimensi dipanggil lebih dulu. Ketergantungan itu implisit, tertanam di dalam urutan kode prosedural.

### b. Cara Rekan Mengetahui Urutan yang Benar

Dalam `pipeline.py` Modul 7, tidak ada cara otomatis bagi rekan untuk mengetahui ketergantungan. Ia harus membaca seluruh kode, mencari tahu tabel apa yang dibaca tiap fungsi, dan menyimpulkan urutan yang diperlukan secara manual. Jika konteks tidak terdokumentasi, ia bisa menjalankan model baru sebelum modelnya siap — dan tidak ada pesan galat yang langsung menunjukkan penyebabnya.

Berbeda dengan dbt: ketergantungan dinyatakan lewat `ref('nama_model')` di dalam SQL model itu sendiri. Rekan cukup menulis `{{ ref('stg_toko') }}` di model barunya, dan dbt secara otomatis menyusun urutan build yang benar dari deklarasi itu. Tidak perlu membaca seluruh pipeline.

### c. Pertanyaan yang Tidak Bisa Dijawab dari SQL Saja

> *Kapan baris ini pertama kali masuk ke gudang, dan pipeline versi berapa yang menghasilkannya?*

SQL hanya merekam apa yang ada di dalam tabel saat kueri dijalankan. Ia tidak menyimpan riwayat jalannya proses yang menghasilkan baris — kapan proses dijalankan, kode versi mana yang aktif saat itu, apakah ada baris yang gagal di tengah jalan, atau batch mana yang bertanggung jawab atas isi tabel sekarang.

Jawaban atas pertanyaan itu ada di luar SQL: di tabel audit seperti `gudang.audit_muat`, di log pipeline, atau di audit dimension yang menghubungkan setiap baris fakta ke catatan batch pemuatannya. Tanpa artefak itu, penelusuran asal-usul data berhenti di permukaan tabel.

## Analisis

Pada Modul 7, ketergantungan antarmodel bersifat implisit — hanya bisa diketahui dengan membaca seluruh `pipeline.py`. Dengan dbt, ketergantungan dideklarasikan lewat `ref` sehingga urutan build ditentukan otomatis dari graf. Ini sekaligus menghasilkan lineage sebagai efek samping, bukan pekerjaan tambahan.

Pertanyaan tentang kapan dan oleh proses mana sebuah baris masuk ke gudang tidak bisa dijawab dari SQL saja karena SQL hanya merekam keadaan tabel, bukan riwayat proses yang mengisinya. Tabel `audit_muat` dan audit dimension mengisi celah itu.

## Kesimpulan

Urutan pemuatan di Modul 7 dijamin secara prosedural — aman selama tidak ada yang mengubah urutan baris di `pipeline.py`. dbt menggantikan jaminan prosedural itu dengan deklarasi eksplisit lewat `ref`, yang sekaligus menghasilkan dokumentasi ketergantungan dan graf lineage secara otomatis. Pertanyaan tentang asal-usul baris data membutuhkan artefak di luar SQL, yaitu tabel audit atau audit dimension.

## Lampiran

- `pre-lab.md` — berkas ini
- `modul-08-dbt/` — direktori proyek dbt
