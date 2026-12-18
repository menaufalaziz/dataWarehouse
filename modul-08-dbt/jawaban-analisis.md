# Laporan Praktikum Modul 08 - Penelusuran Angka dan Analisis

## Identitas

| | |
|---|---|
| **Nama** | Naufal Aziz Ferdian |
| **NIM** | 124450116 |
| **Kelas** | RC |
| **Tanggal** | 18 November 2026 |

---

## Analisis

### Jawaban Pertanyaan Analisis 1

Jika rekan saya mengganti ref dengan nama tabel langsung, ia memperoleh kemudahan untuk menjalankan model secara mandiri tanpa harus membangun seluruh proyek (karena dbt tidak lagi menganggapnya sebagai bagian dari DAG). Namun, ia kehilangan integritas lineage. Graf ketergantungan akan terputus, dan dbt tidak akan tahu bahwa model tersebut bergantung pada model lain. Pendirian saya: praktik ini sangat berbahaya (silent failure). Jika ada perubahan pada tabel hulu, model tersebut tidak akan ikut dibangun ulang secara otomatis, sehingga data bisa menjadi usang tanpa memunculkan error. Penggunaan ref() wajib hukumnya demi orkestrasi yang aman.

### Jawaban Pertanyaan Analisis 2

Data tetap sehat meskipun uji relationships lulus namun banyak baris menunjuk ke unknown (-1). Kedua hal ini tidak bertentangan karena uji relationships hanya memeriksa apakah nilai kunci (misalnya produk_key) ada di tabel dimensi. Baris unknown (-1) memang sengaja dibuat dan ada di tabel dimensi, sehingga uji tersebut lulus. Namun, banyaknya baris unknown mengindikasikan adanya masalah kualitas data di hulu (misalnya produk tidak terdaftar). Uji tambahan yang perlu ditulis adalah uji ambang batas (threshold test) untuk memastikan persentase baris unknown tidak melebihi batas wajar (misalnya < 1%), atau uji not_null pada ID natural di staging sebelum dipetakan ke dimensi.

### Jawaban Pertanyaan Analisis 3

Pengetahuan yang tidak akan pernah muncul di dokumentasi dbt adalah konteks bisnis dan alasan di balik aturan transformasi. Misalnya, dbt docs bisa menampilkan bahwa kolom status memiliki nilai 'BATAL', tetapi dokumentasi tidak akan pernah tahu mengapa transaksi BATAL harus disaring dari fakta (apakah karena aturan akuntansi, kebijakan retur, atau alasan lainnya). Pengetahuan semacam ini (metarule bisnis) seharusnya disimpan di dalam Data Dictionary atau Business Glossary yang dikelola oleh Data Governance, atau ditulis sebagai komentar penjelasan yang sangat detail di dalam file schema.yml pada bagian description.
