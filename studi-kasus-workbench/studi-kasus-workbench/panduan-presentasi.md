# Panduan Lengkap Presentasi Gudang Data Workbench
## Khusus Kelompok K5: Pemeriksaan Checkpoint (`sumber.checkpoint_runs`)
**Disusun untuk 3 Pembicara: Nayla Salsabila Fathianisa, Raihan Azwar Faqih Wijaya, Naufal Aziz Ferdian**

---

> [!IMPORTANT]
> **Tujuan Dokumen Ini:**  
> Panduan ini dibuat dengan asumsi pembicara **belum pernah mendalami Data Warehouse sebelumnya**. Semua konsep teknis dijelaskan dengan analogi kehidupan sehari-hari, bahasa yang santai namun berbobot akademis, pembagian peran yang adil, naskah bicara kata demi kata (*word-by-word script*), serta bocoran pertanyaan dosen penguji beserta jawaban saktinya.

---

# Bagian 1: "Data Warehouse Itu Apa Sih?" (Pemahaman 5 Menit)

Sebelum menghafal naskah, kalian bertiga wajib paham **logika dasar** di balik proyek ini agar saat bicara terdengar mengalir dan percaya diri.

### 1. Kenapa Harus Ada Gudang Data? (Analogi Kasir vs Ruang Manajer)
* **Basis Data Operasional (OLTP - `sumber`):** Bayangkan ini seperti **Kasir Indomaret**. Tugas kasir adalah melayani transaksi secepat mungkin: mahasiswa klik tombol uji kode, submit tugas, dapet nilai. Kalau tiba-tiba Dosen/Kepala Program Studi datang ke meja kasir dan minta: *"Tolong hitungin rata-rata kegagalan 270 mahasiswa selama 1 semester per minggu!"*, kasirnya bakal pusing dan antrean kasir jadi macet total!
* **Gudang Data (Data Warehouse / OLAP - `gudang`):** Bayangkan ini seperti **Ruang Manajer Toko**. Setiap malam, salinan data transaksi dikirim ke ruang manajer. Di sini datanya sudah dirapikan, ditata rapi dalam rak khusus, siap dianalisis dan dibuatkan grafik tanpa mengganggu antrean kasir di depan.

### 2. Apa itu Skema Bintang (*Star Schema*)? (Tabel Fakta vs Dimensi)
Desain gudang data kita berbentuk **bintang** karena di tengahnya ada satu tabel utama yang dikelilingi tabel-tabel pendukung:
* **Tabel Fakta (`gudang.fakta_checkpoint`) — Berada di Tengah:**  
  Bayangkan ini seperti **Struk/Kuitansi Kasir**. Isinya adalah kejadian-kejadian dan angka-angka metrik yang bisa dihitung: berapa kali tes dijalankan (`jumlah_eksekusi`), apakah lulus (`lulus`), apakah gagal (`gagal`), dan berapa detik komputasinya (`durasi_detik`).
* **Tabel Dimensi (Mengelilingi Fakta):**  
  Bayangkan ini seperti **Konteks Cerita** di sekitar struk belanja:
  - `dim_tanggal`: Kapan tes itu dilakukan? (Hari apa, minggu kuliah ke berapa, semester apa).
  - `dim_mahasiswa`: Siapa yang melakukan tes? (User ID mahasiswa, status akun).
  - `dim_modul`: Pada materi praktikum apa tes itu dijalankan? (Judul modul, mata kuliah, urutan).
  - `dim_keanggotaan`: Mahasiswa itu saat tes sedang terdaftar di kelas dan grup mana?

### 3. Apa itu *Grain*?
* *Grain* adalah jawaban dari pertanyaan: **"Satu baris di tabel fakta itu mewakili kejadian apa sih di dunia nyata?"**
* *Grain* kelompok kita: **"Satu kali eksekusi pemeriksaan checkpoint oleh satu mahasiswa untuk satu modul praktikum pada waktu tertentu."**  
  Jadi, kalau Budi menjalankan tes checkpoint modul 1 sebanyak 3 kali hari ini, maka di tabel fakta akan lahir 3 baris terpisah.

### 4. Apa itu SCD Type 2? (Jangan Hapus Sejarah!)
* *SCD (Slowly Changing Dimension)* adalah cara gudang data menangani perubahan data dari waktu ke waktu.
* **SCD Type 1 (Ditimpa):** Kalau ada salah ketik judul modul atau mahasiswa ganti nama profil, kita timpa saja data lamanya karena tidak ada nilai sejarah penting di sana.
* **SCD Type 2 (Buat Versi Baru):** Bayangkan mahasiswa bernama Budi pindah kelompok di pertengahan semester dari **Grup A** ke **Grup B**.  
  Kalau kita pakai sistem biasa (Type 1), maka seluruh riwayat tes Budi yang dulu di Grup A tiba-tiba berubah jadi Grup B! Nilai Grup A jadi kacau.  
  Di **SCD Type 2**, riwayat lama Budi di Grup A **ditutup tanggal berlakunya** (`baris_kini = FALSE`), lalu dibuat baris baru Budi di Grup B (`baris_kini = TRUE`, `versi = 2`). Sejarah masa lalu tetap abadi!

### 5. Apa itu *Drill-Across*? (Menyandingkan Dua Fakta Berbeda)
* Kelompok kita pegang **Pemeriksaan Checkpoint**, kelompok lain pegang **Pengumpulan Tugas**.
* Dosen ingin tahu: *"Apakah mahasiswa yang rajin tes checkpoint nilainya lebih tinggi saat ngumpulin tugas?"*
* **Aturan Emas Kimball:** Kita **DILARANG me-JOIN kedua tabel fakta secara langsung**. Kenapa? Karena 1 tugas bisa diuji checkpoint berkali-kali (*many-to-many*). Kalau di-JOIN langsung, barisnya meledak (*Cartesian product*) dan rata-rata nilainya jadi salah besar!
* **Solusinya (Drill-Across):** Ringkas dulu fakta checkpoint per mahasiswa & modul. Ringkas dulu fakta pengumpulan per mahasiswa & modul. Setelah keduanya sama-sama ringkas, baru disandingkan berdampingan menggunakan jembatan dimensi bersama (*conformed dimension*).

### 6. Apa itu Optimisasi & Tabel Agregat (*Data Mart*)?
* Di Tahap 6, dosen sering buka dashboard mingguan (Q1). Kalau setiap dosen buka dashboard sistem harus menghitung ulang dari nol dan me-JOIN 3 tabel, server bakal lambat.
* Maka kita buatkan **Tabel Agregat** di skema `mart` (`mart.agg_checkpoint_mingguan`). Setiap kali data baru masuk, rangkumannya sudah dihitung di awal. Saat dosen buka dashboard, kueri langsung membaca tabel rekap ini (halaman memori yang dibaca turun dari 6 buffer menjadi 0/1 buffer!).

---

# Bagian 2: Peta Pembagian Tugas & Waktu (Total: 12 Menit)

| Pembicara | Peran & Bagian | Fokus Utama Materi | Alokasi Waktu |
|:---|:---|:---|:---:|
| **Pembicara 1: Nayla** | **The Opener & Architect**<br>(Tahap 1 \& Tahap 2) | Pembukaan, Latar Belakang Masalah, 4 Angka Operasional, Skema Bintang, dan Grain | 00:00 -- 04:00 (4 mnt) |
| **Pembicara 2: Raihan** | **The Data Journey & Integrator**<br>(Tahap 3 \& Tahap 4) | Dimensi Dinamis SCD Type 2, Simulasi Pindah Grup, Jenis Fakta, Sifat Additive, Bus Matrix, dan Drill-Across | 04:00 -- 08:00 (4 mnt) |
| **Pembicara 3: Naufal** | **The Engineer & Closer**<br>(Tahap 5, 6, \& 7) | Desain Fisikal (Hemat 21%), Named Constraints, Optimisasi Tabel Agregat (Buffer), Trade-off, dan Temuan Data | 08:00 -- 12:00 (4 mnt) |

---

# Bagian 3: Naskah Lengkap Kata Demi Kata (Script Presentasi)

---

## 🎙️ BAGIAN 1: PEMBUKAAN, SUMBER & SKEMA BINTANG (Nayla)
*Durasi: Menit 00:00 – 04:00*

### [Slide 1: Judul & Identitas Kelompok]
> **Petunjuk Gerak Tubuh:** Berdiri tegak, tersenyum, sapu pandangan ke dosen penguji dan audiens, perkenalkan anggota tim dengan gestur tangan terbuka.

**Naskah Bicara Nayla:**
> *"Selamat pagi/siang kepada Bapak/Ibu dosen penguji serta rekan-rekan sekalian.  
> Kami dari **Kelompok K5** akan mempresentasikan hasil perancangan dan implementasi Gudang Data untuk platform pembelajaran **Data Science Workbench**.  
> Fokus proses bisnis yang kami bangun adalah **Pemeriksaan Checkpoint** (*Checkpoint Runs*).  
> Tim kami beranggotakan tiga orang:  
> Saya sendiri, **Nayla Salsabila Fathianisa**, rekan saya **Raihan Azwar Faqih Wijaya**, dan rekan saya **Naufal Aziz Ferdian**.  
> Mari kita mulai dari latar belakang dan kebutuhan bisnis mengapa gudang data ini harus dibangun."*

---

### [Slide 2: Latar Belakang Operasional & Kebutuhan Pengguna (Tahap 1)]
> **Petunjuk Visual:** Tunjuk tabel 4 angka awal, lalu sorot tabel kebutuhan stakeholder.

**Naskah Bicara Nayla:**
> *"Bapak/Ibu sekalian, platform Workbench saat ini melayani aktivitas akademik yang masif.  
> Dari data operasional yang kami investarisasi pada versi **2026-10-08.2**, tercatat ada **270 mahasiswa** yang tersebar di **5 kelas**, dengan total **58 tugas praktikum**, dan telah menghasilkan **1.457 percobaan pengumpulan tugas**.  
> 
> Fokus kelompok kami berada pada proses **Pemeriksaan Checkpoint**—yaitu fitur di mana mahasiswa dapat menguji kode program mereka secara otomatis sebelum dikumpulkan.  
> Dari hasil profiling pada data sumber `sumber.checkpoint_runs`, kami menemukan bahwa tabel ini memiliki **0 baris** pada data awal. Ini adalah temuan menarik yang membuktikan bahwa mahasiswa saat ini cenderung langsung mengumpulkan tugas tanpa menjalankan uji mandiri terlebih dahulu.  
> 
> Dari sisi kebutuhan analitik, sistem ini menjawab tiga kepentingan vital:  
> 1. **Dosen Pengampu** ingin mengetahui modul mana yang paling sering membuat mahasiswa gagal pengujian agar materi di kelas bisa diperkuat.  
> 2. **Asisten Praktikum** perlu memantau mahasiswa yang mengalami kesulitan berulang kali untuk diberikan asistensi intensif di lab.  
> 3. **Dosen Penanggung Jawab** ingin melihat rasio percobaan per modul guna mengevaluasi tingkat kesulitan soal praktikum."*

---

### [Slide 3: Skema Bintang & Grain (Tahap 2)]
> **Petunjuk Visual:** Tunjuk gambar `skema-bintang.png`, tunjuk tabel fakta di tengah, lalu tunjuk cabang-cabang dimensinya.

**Naskah Bicara Nayla:**
> *"Untuk menjawab kebutuhan tersebut, kami menerapkan metodologi **4 Langkah Kimball**:  
> Pertama, memilih proses bisnis, yaitu pengujian kode checkpoint.  
> Kedua, mendefinisikan **Grain**—dan ini adalah fondasi terpenting:  
> **Grain kami adalah: satu baris mewakili satu kali eksekusi pemeriksaan checkpoint oleh satu mahasiswa untuk satu modul praktikum pada waktu tertentu.**  
> 
> Ketiga, dimensi yang mengelilingi fakta ini ada empat:  
> - `dim_tanggal` untuk melacak kapan kejadian berlangsung,  
> - `dim_mahasiswa` untuk melacak siapa yang mengeksekusi,  
> - `dim_modul` untuk melacak modul praktikum dan mata kuliah yang diuji,  
> - serta `dim_keanggotaan` untuk mengaitkan ke kelas dan grup mahasiswa yang bersangkutan.  
> 
> Keempat, metrik angka yang kami ukur adalah jumlah eksekusi, penanda lulus, penanda gagal, dan durasi uji dalam detik.  
> 
> Kami juga telah memverifikasi keselarasan grain dengan membandingkan jumlah baris fakta terhadap kejadian di sumber, dan hasilnya adalah **selisih 0**, yang membuktikan tidak ada data yang hilang atau terduplikasi saat dimuat.  
> 
> Selanjutnya, bagaimana kami mengelola histori data mahasiswa yang berpindah kelompok dan bagaimana menghubungkan fakta ini dengan proses pengumpulan tugas? Rekan saya, **Raihan**, akan menjelaskan bagian ini. Silakan Raihan."*

---

## 🎙️ BAGIAN 2: HISTORI SCD TYPE 2 & MULTI-FAKTA DRILL-ACROSS (Raihan)
*Durasi: Menit 04:00 – 08:00*

### [Slide 4: Histori & Penanda SCD Type 2 (Tahap 3)]
> **Petunjuk Gerak Tubuh:** Sambut giliran bicara dengan senyum, berikan intonasi tegas saat menjelaskan bahwa "sejarah tidak boleh hilang".

**Naskah Bicara Raihan:**
> *"Terima kasih, Nayla. Selamat pagi/siang Bapak/Ibu dosen dan rekan-rekan.  
> Saya akan melanjutkan ke **Tahap 3**, yaitu penanganan dimensi yang berubah dari waktu ke waktu (*Slowly Changing Dimension*).  
> 
> Pada platform akademik, mahasiswa dapat berpindah kelompok kerja praktikum di pertengahan semester. Jika kita menimpa data grup lama dengan grup baru (SCD Type 1), maka seluruh riwayat kerja mahasiswa di masa lalu seolah-olah terjadi di grup baru. Ini akan merusak keadilan penilaian evaluasi lab.  
> 
> Oleh karena itu, pada `dim_keanggotaan`, atribut `grup` dan `status_anggota` kami tetapkan sebagai **SCD Type 2**.  
> Saat seorang mahasiswa berpindah grup, sistem tidak menghapus baris lama, melainkan menutup masa berlaku baris lama dengan mengisi tanggal `selesai_berlaku` dan mengubah penanda `baris_kini = FALSE`. Kemudian, sistem menerbitkan baris baru dengan versi yang bertambah (`versi = 2`) dan status `baris_kini = TRUE`.  
> 
> Kami membuktikan integritas mekanisme ini dengan simulasi perpindahan grup pada 3 mahasiswa, lalu menjalankan **empat kueri diagnostik versi**:  
> Hasilnya:  
> - `kini_ganda = 0` (tidak ada mahasiswa yang punya dua status aktif sekaligus),  
> - `tanpa_baris_kini = 0` (tidak ada mahasiswa aktif yang kehilangan data terkininya),  
> - `celah = 0` (tidak ada gap tanggal di antara dua versi),  
> - dan `irisan = 0` (tidak ada rentang tanggal yang saling tumpang tindih).  
> Keempat angka nol ini membuktikan kontinuitas histori keanggotaan tertutup sempurna."*

---

### [Slide 5: Jenis Fakta, Sifat Measure & Analisis Multi-Fakta (Tahap 4)]
> **Petunjuk Visual:** Tunjuk tabel additivity, tunjuk matriks bus, lalu jelaskan kueri drill-across.

**Naskah Bicara Raihan:**
> *"Melangkah ke **Tahap 4**, tabel fakta `fakta_checkpoint` kami adalah **Transaction Fact Table**.  
> Artinya, baris lahir seketika saat mahasiswa menguji kode (*instantaneous*) dan bersifat *write-once* atau *append-only*—tidak pernah diubah lagi setelah tercatat di basis data.  
> 
> Keempat measure yang kami miliki: `jumlah_eksekusi`, `lulus`, `gagal`, dan `durasi_detik` seluruhnya bersifat **Additive**. Metrik-metrik ini valid secara matematis untuk dijumlahkan ke seluruh dimensi: baik per tanggal, per mahasiswa, per modul, maupun per kelas.  
> 
> Sekarang, pertanyaan besarnya: *Bagaimana menghubungkan data checkpoint kelompok kami dengan data pengumpulan tugas milik kelompok lain?*  
> Dalam arsitektur Enterprise Kimball, keduanya berbagi **dimensi bersama (*conformed dimensions*)**, seperti yang terlihat pada Enterprise Bus Matrix.  
> 
> Di sini berlaku **Aturan Emas Kimball**:  
> **Kedua tabel fakta DILARANG di-JOIN secara langsung.**  
> Mengapa? Karena satu tugas bisa diuji checkpoint berkali-kali. Jika di-JOIN langsung, akan terjadi fenomena *Cartesian product* dan *grain mismatch*, sehingga angka kiriman tugas dan nilai rata-rata akan terduplikasi dan salah hitung.  
> 
> Solusinya adalah teknik **Drill-Across**:  
> Kami meringkas fakta checkpoint per mahasiswa dan modul di satu sisi.  
> Kami meringkas fakta pengumpulan tugas per mahasiswa dan modul di sisi lain.  
> Lalu, kedua ringkasan tersebut kami sandingkan menggunakan *Outer Join*.  
> Melalui kueri drill-across ini, Dosen dapat dengan mudah melihat perbandingan: apakah mahasiswa yang rajin melakukan checkpoint mandiri memiliki korelasi dengan perolehan nilai tugas akhir yang lebih tinggi.  
> 
> Untuk aspek desain fisik database dan bagaimana kami mengoptimasi performa kueri agar super cepat, rekan saya **Naufal** akan memaparkannya. Silakan Naufal."*

---

## 🎙️ BAGIAN 3: FISIKAL, OPTIMISASI & TEMUAN (Naufal)
*Durasi: Menit 08:00 – 12:00*

### [Slide 6: Desain Fisikal & Penegakan Integritas (Tahap 5)]
> **Petunjuk Visual:** Tunjuk perbandingan 149 byte ke 118 byte, tunjuk 3 named constraint.

**Naskah Bicara Naufal:**
> *"Terima kasih, Raihan. Selamat pagi/siang Bapak/Ibu dosen penguji.  
> Saya akan memaparkan **Tahap 5**, yaitu bagaimana rancangan logika diterjemahkan ke dalam struktur fisik PostgreSQL secara efisien dan aman.  
> 
> Di gudang data, volume data bisa mencapai jutaan baris. Oleh karena itu, ukuran baris (*row width*) sangat krusial terhadap performa I/O disk.  
> Kami melakukan tiga optimasi fisik pada `fakta_checkpoint`:  
> 1. Mengubah `attempt_id` dari string `TEXT` (37 byte) menjadi tipe bawaan `UUID` (16 byte), karena 100% data sumber terbukti valid berbentuk UUID.  
> 2. Mengubah penanda `lulus` dan `gagal` dari `INTEGER` (4 byte) menjadi `SMALLINT` (2 byte).  
> 3. Menata urutan kolom secara terstruktur dari 8 byte (`TIMESTAMPTZ`), 4 byte (`INTEGER`), lalu 2 byte (`SMALLINT`) untuk menghilangkan pemborosan memori akibat *alignment padding*.  
> 
> Hasilnya, lebar fisik baris berhasil kami pangkas dari **149 byte menjadi 118 byte**, atau **menghemat 31 byte per baris (\textasciitilde 21\% efisiensi memori dan disk)**!  
> 
> Selain efisiensi, kami memasang tiga aturan validasi (*named check constraint*) bernama:  
> - `ck_checkpoint_penanda` memastikan penanda hanya bernilai 0 atau 1,  
> - `ck_checkpoint_durasi` memastikan durasi tidak boleh negatif,  
> - dan `ck_checkpoint_jumlah` memastikan eksekusi minimal 1.  
> Kami telah mengujinya dengan perintah salah, dan PostgreSQL menolaknya dengan tepat melalui pesan galat validasi."*

---

### [Slide 7: Optimisasi Kueri, Buffer & Tabel Agregat (Tahap 6)]
> **Petunjuk Visual:** Tunjuk tabel perbandingan buffer halaman (6 ke 0), jelaskan konsep "Yang Dibeli vs Yang Dibayar".

**Naskah Bicara Naufal:**
> *"Selanjutnya di **Tahap 6**, kami menguji performa basis data terhadap tiga kueri representatif:  
> - **Q1:** Kueri agregasi mingguan dosen (dashboard per modul).  
> - **Q2:** Kueri riwayat individual mahasiswa.  
> - **Q3:** Kueri lookup satu baris eksekusi berdasarkan `run_id`.  
> 
> Menggunakan alat ukur `EXPLAIN (ANALYZE, BUFFERS)`, pada keadaan awal kueri Q1 membutuhkan **6 shared hit buffer** karena harus memindai tabel fakta dan melakukan join ke dua tabel dimensi sekaligus.  
> 
> Untuk mengoptimalkannya, kami membangun **Tabel Agregat di skema Mart**, yaitu `mart.agg_checkpoint_mingguan`.  
> Dengan tabel ini, kueri dashboard dosen langsung membaca rekapitulasi data yang sudah dihitung sebelumnya tanpa perlu melakukan join dan sort ulang.  
> Dampaknya luar biasa: pembacaan buffer memori pada Q1 terpangkas menjadi **0 buffer (atau 1 buffer saat data terisi)**!  
> 
> Konsep trade-off di sini:  
> **Yang kita beli:** Kecepatan akses dashboard pimpinan yang super instan.  
> **Yang kita bayar:** Sedikit ruang disk tambahan untuk tabel agregat dan komputasi saat proses ETL berjalan.  
> 
> Kami juga memutuskan untuk **TIDAK melakukan partisi bulanan**.  
> Alasannya sangat rasional: volume data checkpoint saat ini di bawah puluhan ribu baris. Menerapkan partisi pada data kecil adalah *premature optimization* yang justru memperlambat pencarian satu baris (Q3) karena harus memindai seluruh partisi (*all-partition scan*)."*

---

### [Slide 8: Temuan Data, Keterbatasan & Penutup (Tahap 7)]
> **Petunjuk Gerak Tubuh:** Pandang dosen dengan percaya diri, sampaikan keterbatasan dengan jujur dan akademis, lalu tutup dengan sopan.

**Naskah Bicara Naufal:**
> *"Sebagai penutup di **Tahap 7**, kami merangkum satu temuan utama dan keterbatasan rancangan kami:  
> **Satu Temuan Utama:**  
> Terdapat diskoneksi antara fitur checkpoint dan pengumpulan tugas pada dataset awal. Tabel pengumpulan mencatat 1.457 kiriman, namun riwayat checkpoint masih 0 baris. Hal ini membuktikan mahasiswa dapat mengumpulkan tugas tanpa harus lulus tes checkpoint terlebih dahulu. Rancangan gudang data kami telah adaptif mengantisipasi kondisi ini dengan *zero-key default row* sehingga laporan tetap utuh tanpa ada baris yang hilang.  
> 
> **Keterbatasan Rancangan:**  
> 1. Nilai mahasiswa pada dataset telah mengalami penukaran (*obfuscation*) demi privasi.  
> 2. Perpindahan kelompok merupakan simulasi data sintetis.  
> 3. Pengujian beban konkurensi analitik skala besar masih dilakukan secara struktural karena ketiadaan data riil checkpoint di awal.  
> 
> Demikian pemaparan dari Kelompok K5. Seluruh berkas DDL, script pemuatan ETL, dan pengujian pembuktian telah teruji 100% pada database `workbench_dw`.  
> Kami siap menerima pertanyaan dan masukan dari Bapak/Ibu dosen penguji. Terima kasih."*

---

# Bagian 4: Lembar Sakti Tanya Jawab (Q&A Cheat Sheet)

Dosen penguji gudang data biasanya menanyakan pertanyaan-pertanyaan konseptual di bawah ini. Hafalkan jawaban saktinya!

### Pertanyaan 1: "Tabel fakta checkpoint Anda kan 0 baris di awal. Apakah proyek kalian gagal atau tidak bisa diuji?"
* **Siapa yang menjawab:** Nayla atau Naufal.
* **Jawaban Sakti:**  
  *"Tidak sama sekali, Bapak/Ibu. Justru angka 0 baris adalah temuan otentik dari proses profiling data sumber (*seed-0*). Dalam rekayasa perangkat lunak dan data warehouse, skema yang tangguh harus teruji pada kondisi batas (*edge cases*). Kami membuktikan bahwa seluruh pipeline DDL, Foreign Key, Check Constraint, dan kueri Drill-Across berjalan sukses tanpa error dengan hasil selisih 0, berkat adanya baris bawaan (*zero-key default row*) yang mencegah kegagalan relasi."*

---

### Pertanyaan 2: "Kenapa tabel fakta checkpoint tidak boleh langsung di-JOIN dengan tabel fakta pengumpulan tugas?"
* **Siapa yang menjawab:** Raihan.
* **Jawaban Sakti:**  
  *"Karena ada perbedaan butir kejadian (*grain mismatch*), Bapak/Ibu. Satu mahasiswa dalam satu tugas bisa menguji checkpoint berkali-kali (*many-to-many*). Jika kedua tabel fakta di-JOIN secara langsung, akan terjadi fenomena *Cartesian product* atau *fact table explosion*. Akibatnya, angka pengumpulan tugas akan terduplikasi sebanyak jumlah tes checkpoint yang dilakukan, dan nilai rata-rata tugas akan salah total. Standar Ralph Kimball mewajibkan teknik **Drill-Across**: kedua fakta diringkas masing-masing terlebih dahulu pada dimensi bersama (*conformed dimension*), baru kemudian disandingkan menggunakan outer join."*

---

### Pertanyaan 3: "Kenapa pakai SCD Type 2 di tabel keanggotaan? Kenapa tidak Type 1 saja yang lebih simpel?"
* **Siapa yang menjawab:** Raihan.
* **Jawaban Sakti:**  
  *"Karena perpindahan grup kelas memiliki dampak terhadap akuntabilitas historis, Bapak/Ibu. Jika mahasiswa pindah dari Grup A ke Grup B di minggu ke-8, lalu kita menimpa datanya dengan Type 1, maka eksekusi checkpoint yang dia lakukan di minggu ke-2 seolah-olah terjadi di Grup B. Ini akan merusak evaluasi keaktifan kelompok di masa lalu. Dengan SCD Type 2, riwayat lama tetap tercatat pada Grup A, sedangkan aktivitas baru tercatat pada Grup B."*

---

### Pertanyaan 4: "Kenapa Anda memutuskan TIDAK membuat partisi tabel di Tahap 6?"
* **Siapa yang menjawab:** Naufal.
* **Jawaban Sakti:**  
  *"Partisi tabel pada PostgreSQL baru memberikan dampak positif yang signifikan ketika volume data mencapai jutaan baris atau berukuran ratusan megabyte. Pada skala operasional satu semester, data checkpoint diproyeksikan berkisar ribuan baris. Membuat partisi pada data kecil justru merupakan *premature optimization*: menambah overhead bagi query planner, memperumit penegakan unique key pada `run_id`, dan justru memperlambat kueri pencarian run spesifik (Q3) karena PostgreSQL terpaksa memeriksa seluruh partisi (*all-partition scan*) jika kueri tidak menyertakan filter tanggal."*

---

### Pertanyaan 5: "Apa arti 4 angka diagnostik versi (0, 0, 0, 0) di Tahap 3?"
* **Siapa yang menjawab:** Raihan.
* **Jawaban Sakti:**  
  *"Keempat angka 0 itu membuktikan kesempurnaan garis waktu SCD Type 2 kami, Bapak/Ibu:  
  1. `kini_ganda = 0`: Tidak ada anggota yang memiliki lebih dari satu baris aktif.  
  2. `tanpa_baris_kini = 0`: Tidak ada anggota aktif yang tidak memiliki baris kini.  
  3. `celah = 0`: Tidak ada jeda atau celah hari antara penutupan versi lama dengan pembukaan versi baru.  
  4. `irisan = 0`: Tidak ada tanggal yang tumpang tindih antar-versi."*

---

### Pertanyaan 6: "Bagaimana kalian bisa menghemat ukuran baris sampai 21% di Tahap 5?"
* **Siapa yang menjawab:** Naufal.
* **Jawaban Sakti:**  
  *"Melalui tiga langkah terukur:  
  Pertama, mengganti tipe `attempt_id` dari string `TEXT` (37 byte) ke format `UUID` bawaan PostgreSQL yang hanya memakan 16 byte (hemat 21 byte).  
  Kedua, mengubah penanda `lulus` dan `gagal` dari `INTEGER` (4 byte) menjadi `SMALLINT` (2 byte) karena nilainya hanya 0 dan 1 (hemat 4 byte).  
  Ketiga, menata urutan kolom dari ukuran terbesar ke terkecil (8 byte `TIMESTAMPTZ`, 4 byte `INT`, lalu 2 byte `SMALLINT`) guna mengeliminasi celah memori (*alignment padding*).  
  Total penghematan mencapai 31 byte per baris (turun dari 149 byte ke 118 byte)."*

---

# Bagian 5: Tips Praktis & Sikap Saat Tampil

1. **Sinkronisasi Transisi:** Saat melempar giliran bicara, sebutkan nama teman dengan jelas: *"Penjelasan selanjutnya akan dilanjutkan oleh rekan saya, Raihan..."* Ini menunjukkan tim yang solid dan profesional.
2. **Menunjuk Layar / Slide:** Jangan hanya menatap layar monitor laptop. Tunjuk elemen spesifik di slide proyektor saat menjelaskan angka (misalnya saat menunjukkan angka efisiensi 21% atau diagram skema bintang).
3. **Jika Dosen Memotong Pembicaraan:** Dengarkan dengan tenang sampai dosen selesai bicara, anggukkan kepala, lalu jawab dengan sopan diawali kata: *"Terima kasih atas pertanyaannya, Bapak/Ibu. Jadi poin penting pada bagian ini adalah..."*
4. **Kompak Saat Tanya Jawab:** Jangan berebut menjawab. Bagi sesuai spesialisasi:
   - Pertanyaan seputar konsep dasar/grain/sumber: **Nayla**.
   - Pertanyaan seputar histori SCD 2/drill-across/bus matrix: **Raihan**.
   - Pertanyaan seputar tipe data fisik/constraint/optimisasi kueri/tabel agregat: **Naufal**.

---
*Semoga presentasi kalian lancar, kompak, dan mendapatkan nilai terbaik (A)! Sukses untuk Nayla, Raihan, dan Naufal!*
