# Catatan EXPLAIN OLAP: GROUPING SETS vs UNION ALL

| Komponen | Isi |
|---|---|
| Nama | Naufal Aziz Ferdian |
| NIM | 124450116 |
| Kelas | RC |
| Tanggal | 25 November 2026 |

Perbandingan dilakukan dengan membandingkan total halaman (shared hit + read), bukan waktu eksekusi (detik), sesuai protokol Modul 6. Pengukuran dijalankan **tiga kali** dan hasilnya konsisten.

| Konstruksi | Seq Scan fakta | Buffers (hit) | Buffers (read) | Total halaman | Temp |
|---|---:|---:|---:|---:|---:|
| GROUPING SETS | 85 | 1 | 9.588 | 9.589 | 0 |
| UNION ALL | 255 | 3.837 | 16.521 | 20.358 | 0 |

## Kesimpulan

- `GROUPING SETS` membaca tabel fakta **satu kali** (85 partisi), sedangkan `UNION ALL` membacanya **tiga kali** (255 partisi).
- Total halaman yang disentuh: 9.589 vs 20.358 (2,12×). Rasio ini tidak tepat tiga kali lipat karena rencana eksekusi kedua query berbeda (misalnya perbedaan jumlah pembacaan pada tabel dimensi atau operasi paralel). Penyebab pastinya belum diperiksa lebih lanjut.
- Kedua rencana tidak menunjukkan baris `temp`, artinya pengurutan untuk `GROUPING SETS` muat di `work_mem` dan tidak tumpah ke disk.
- Biaya tambahan `GROUPING SETS` (jika ada) hanya di memori, jauh lebih murah daripada I/O tambahan pada `UNION ALL`.
