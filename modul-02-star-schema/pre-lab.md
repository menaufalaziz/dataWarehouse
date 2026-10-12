# Pre-lab
> by : Naufal Aziz Ferdian(124450116)

## a. Mengapa tabel fakta tidak menyimpan nama produk secara langsung?
Karena tabel fakta hanya menyimpan peristiwa dan ukurannya karena fungsinmya untuk menjawab pertanyaan bisnis. Data nama produk disimpan di tabel dimensi
## b. Berapa baris yang Anda harapkan ada pada fakta_penjualan, dan dari query mana angka itu berasal?
```sql
SELECT count(*)
FROM src_oltp.transaksi_item ti
JOIN src_oltp.transaksi t ON t.id = ti.transaksi_id
WHERE t.status <> 'batal';
```

```
Dengan begini akan terambil 100 baris
```
## c.  Transaksi berstatus batal akan Anda muat atau saring? Tuliskan keputusannya sekarang, sebelum menulis DDL.
saya akan saring



