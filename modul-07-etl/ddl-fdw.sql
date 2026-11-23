-- =============================================================================
-- Modul 07 -- Menghubungkan dua sumber tambahan (postgres_fdw)
-- Dijalankan pada: nusamart_dw (port 5434)
--
--   Dari Terminal mata kuliah (kata sandi dibaca dari berkas sandi Workbench):
--     psql -p 5434 -d nusamart_dw \
--       -v sandi="$(head -n 1 "$PGPASSFILE" | cut -d: -f5)" \
--       -f modul-07-etl/ddl-fdw.sql
--
-- Pola yang sama dengan src_oltp pada Modul 2. Ketiga basis data sumber
-- berada pada server source yang sama (localhost:5433); yang berbeda hanya
-- dbname dan schema asalnya: kedua sumber tambahan memakai schema public.
-- =============================================================================

\set on_error_stop on
SET client_min_messages = warning;   -- sembunyikan NOTICE dari ... IF EXISTS

CREATE EXTENSION IF NOT EXISTS postgres_fdw;

CREATE SERVER IF NOT EXISTS src_barat FOREIGN DATA WRAPPER postgres_fdw
  OPTIONS (host 'localhost', port '5433', dbname 'nusamart_barat');
CREATE SERVER IF NOT EXISTS src_timur FOREIGN DATA WRAPPER postgres_fdw
  OPTIONS (host 'localhost', port '5433', dbname 'nusamart_timur');

DROP USER MAPPING IF EXISTS FOR CURRENT_USER SERVER src_barat;
CREATE USER MAPPING FOR CURRENT_USER SERVER src_barat
  OPTIONS (user 'praktikum', password :'sandi');

DROP USER MAPPING IF EXISTS FOR CURRENT_USER SERVER src_timur;
CREATE USER MAPPING FOR CURRENT_USER SERVER src_timur
  OPTIONS (user 'praktikum', password :'sandi');

DROP SCHEMA IF EXISTS src_barat CASCADE;
CREATE SCHEMA src_barat;
IMPORT FOREIGN SCHEMA public FROM SERVER src_barat INTO src_barat;

DROP SCHEMA IF EXISTS src_timur CASCADE;
CREATE SCHEMA src_timur;
IMPORT FOREIGN SCHEMA public FROM SERVER src_timur INTO src_timur;

-- Lima tabel asing per sumber.
SELECT foreign_table_schema AS skema, foreign_table_name AS tabel_asing
FROM   information_schema.foreign_tables
WHERE  foreign_table_schema IN ('src_barat', 'src_timur')
ORDER  BY 1, 2;
