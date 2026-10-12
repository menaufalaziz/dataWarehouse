# Bukti Constraint

| Constraint | Jenis | Menjamin |
|---|---|---|
| `uq_dim_produk_kini` | indeks unik parsial | satu baris kini per produk |
| `ex_dim_produk_rentang` | exclusion (GiST) | rentang berlaku satu produk tidak beririsan |

# Versi barisan ditolak (B.2)
Galat
23P01
baris 9
conflicting key value violates exclusion constraint "ex_dim_produk_rentang"

Detail: Key (produk_id, daterange(mulai_berlaku, selesai_berlaku, '[)'::text))=(1, [2024-06-01,2024-12-31)) conflicts with existing key (produk_id, daterange(mulai_berlaku, selesai_berlaku, '[)'::text))=(1, [2020-01-01,9999-12-31)).
