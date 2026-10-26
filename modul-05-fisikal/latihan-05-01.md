# Latihan Mandiri 5.1
> by : Naufal Aziz Ferdian

```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(f.subtotal)
FROM   gudang.fakta_penjualan f
WHERE  f.tanggal_key = 20240315;
```



Saya akan memberikan index pada kolom subtotal karena pada tabel fata transaction, kolom ini akan sering diakses untuk analsis.
# Membuat index pada kolom subtotal
```sql
create index idx_subtotal on gudang.fakta_penjualan(subtotal);
```