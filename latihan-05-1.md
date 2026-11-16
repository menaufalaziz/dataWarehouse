# Latihan Mandiri 5.1
> by : Naufal Aziz Ferdian

```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(f.subtotal)
FROM   gudang.fakta_penjualan f
WHERE  f.tanggal_key = 20240315;
```



Saya akan memberikakn index pada kolom subtotal karena pada tabel fata transaction, kolom ini akan sering diakses untuk analsis.

Sebelum membuat index pada kolom subtotal saya akan memprediksi berapa halaman yang akan dibaca:
subtotal adalah kolom dengan constraint INTEGER
perlu dengan bit sebanyak 12
jadi saya memperidiksi akan membaca total 30 halaman


# Membuat index pada kolom subtotal
```sql
create index idx_subtotal on gudang.fakta_penjualan(subtotal);
```
dan menjalankan EXPLAIN(ANALYZE, BUFFER)
```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT subtotal FROM gudang.fakta_penjualan;
```

Seq Scan on fakta_penjualan  (cost=0.00..3233.02 rows=97802 width=8) (actual time=0.039..20.389 rows=97802 loops=1)
2	  Buffers: shared hit=2255
3	Planning:
4	  Buffers: shared hit=86 read=1 dirtied=2
5	Planning Time: 0.570 ms
6	Execution Time: 26.938 ms


dengan menjalankan seq scan maka didapatkan baris terbaca 97802 atau sekitar 47 halaman 

ini mempunyai selisih sekitar 17 halaman dengan tebakan saya