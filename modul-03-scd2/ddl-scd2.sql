-- @dw
-- harga_jual belum ada pada Modul 2; ia ditambahkan sekarang karena
-- justru atribut inilah yang akan berubah.
ALTER TABLE dim_produk ADD COLUMN harga_jual      NUMERIC(12,2);
ALTER TABLE dim_produk ADD COLUMN mulai_berlaku   DATE;
ALTER TABLE dim_produk ADD COLUMN selesai_berlaku DATE;
ALTER TABLE dim_produk ADD COLUMN baris_kini      BOOLEAN;
ALTER TABLE dim_produk ADD COLUMN versi           SMALLINT;


-- Baris yang sudah ada menjadi versi pertama, berlaku sejak awal data.
UPDATE dim_produk
SET    mulai_berlaku   = DATE '2020-01-01',
       selesai_berlaku = DATE '9999-12-31',
       baris_kini      = TRUE,
       versi           = 1;

-- Harga diambil dari staging dengan join, bukan subquery per baris.
UPDATE dim_produk d
SET    harga_jual = sp.harga_jual
FROM   staging_produk sp
WHERE  sp.produk_id = d.produk_id;

ALTER TABLE dim_produk ALTER COLUMN mulai_berlaku   SET NOT NULL;
ALTER TABLE dim_produk ALTER COLUMN selesai_berlaku SET NOT NULL;
ALTER TABLE dim_produk ALTER COLUMN baris_kini      SET NOT NULL;

COMMENT ON COLUMN dim_produk.mulai_berlaku   IS 'Awal masa berlaku versi (inklusif).';
COMMENT ON COLUMN dim_produk.selesai_berlaku IS 'Akhir masa berlaku versi (eksklusif); 9999-12-31 untuk versi kini.';
COMMENT ON COLUMN dim_produk.baris_kini      IS 'TRUE hanya pada versi yang berlaku sekarang.';

-- Constraint Modul 2 kini menghalangi versi kedua.
ALTER TABLE dim_produk DROP CONSTRAINT dim_produk_produk_id_key;

-- Aturan yang benar: satu baris kini per produk.
CREATE UNIQUE INDEX uq_dim_produk_kini
  ON dim_produk (produk_id) WHERE baris_kini;

SELECT COUNT(*)                            AS baris_dimensi,
       COUNT(DISTINCT produk_id)           AS produk_berbeda,
       COUNT(*) FILTER (WHERE baris_kini)  AS baris_kini,
       MAX(versi)                          AS versi_tertinggi,
       COUNT(*) FILTER (WHERE harga_jual IS NULL) AS harga_kosong
FROM   dim_produk;

-- Batas '[)': bawah inklusif, atas eksklusif. selesai_berlaku versi lama
-- boleh sama persis dengan mulai_berlaku versi baru tanpa dianggap beririsan.
ALTER TABLE dim_produk ADD CONSTRAINT ex_dim_produk_rentang
  EXCLUDE USING gist (
    produk_id WITH =,
    daterange(mulai_berlaku, selesai_berlaku, '[)') WITH &&
  );

SELECT conname AS nama_constraint,
       CASE contype WHEN 'p' THEN 'primary key'
                    WHEN 'u' THEN 'unique'
                    WHEN 'x' THEN 'exclusion'
                    WHEN 'c' THEN 'check'
                    WHEN 'f' THEN 'foreign key' END AS jenis
FROM   pg_constraint
WHERE  conrelid = 'dim_produk'::regclass
ORDER  BY contype, conname;




