# Pre-lab Modul 08

## Identitas

- Nama: Naufal Aziz Ferdian
- NIM: 124450116
- Kelas: RC
- Tanggal: 16 November 2026

## Jawaban

**a. Pada Modul 7 Anda menulis urutan pemuatan sendiri di dalam pipeline.py. Bagaimana Anda memastikan dimensi selalu dimuat sebelum fakta?**
Pada Modul 7, saya memastikan urutan pemuatan dengan memanggil fungsi secara berurutan di dalam skrip `jalankan()`: fungsi `muat_dimensi()` dipanggil terlebih dahulu, baru kemudian `muat_fakta()`. Hal ini dilakukan secara manual oleh saya sendiri agar fakta tidak menunjuk ke dimensi yang belum ada.

**b. Bila seorang rekan menambah satu model baru yang bergantung pada model Anda, bagaimana ia tahu urutan yang benar?**
Di dbt, rekan tersebut tidak perlu tahu urutan manualnya. Ia cukup menggunakan fungsi `{{ ref('nama_model_anda') }}` di dalam kode SQL-nya. dbt akan otomatis membaca ketergantungan ini dan menyusun urutan build yang benar (DAG - Directed Acyclic Graph).

**c. Sebutkan satu pertanyaan tentang data yang tidak dapat dijawab dengan membaca kode SQL saja.**
"Kapan tepatnya (tanggal dan jam) baris data ini dimuat ke dalam gudang, dan dari batch pemuatan yang mana?" Kode SQL hanya mendefinisikan *apa* data yang ditarik, tetapi tidak mencatat *kapan* eksekusinya berjalan atau *batch* mana yang menghasilkannya. Untuk menjawab ini, kita memerlukan metadata tambahan seperti Audit Dimension.
