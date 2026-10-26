-- =============================================================================
-- Studi Kasus Workbench -- Menyambungkan gudang ke data kasus (postgres_fdw)
-- Dijalankan pada: workbench_dw (server dw), cukup sekali per laptop
--
--   Dari Terminal mata kuliah (kata sandi dibaca dari berkas sandi Workbench):
--     psql -p 5434 -d workbench_dw \
--       -v sandi="$(head -n 1 "$PGPASSFILE" | cut -d: -f5)" \
--       -f studi-kasus-workbench/00-sambung-sumber.sql
--
-- Data kasus berada di basis data workbench_oltp pada server source, sedangkan
-- gudang yang Anda bangun berada di workbench_dw pada server dw. Satu query
-- tidak dapat membaca dua server sekaligus. postgres_fdw membuat tabel
-- workbench.* di sumber tampak sebagai tabel asing pada schema sumber di gudang.
-- Caranya sama dengan Modul 02.
-- =============================================================================

-- \set ON_ERROR_STOP on
SET client_min_messages = warning;

CREATE EXTENSION IF NOT EXISTS postgres_fdw;
CREATE EXTENSION IF NOT EXISTS btree_gist;

CREATE SERVER IF NOT EXISTS src_workbench FOREIGN DATA WRAPPER postgres_fdw
  OPTIONS (host 'localhost', port '5433', dbname 'workbench_oltp');

DROP USER MAPPING IF EXISTS FOR CURRENT_USER SERVER src_workbench;
CREATE USER MAPPING FOR CURRENT_USER SERVER src_workbench
  OPTIONS (user 'praktikum', password :'sandi');

DROP SCHEMA IF EXISTS sumber CASCADE;
CREATE SCHEMA sumber;
IMPORT FOREIGN SCHEMA workbench FROM SERVER src_workbench INTO sumber;

CREATE SCHEMA IF NOT EXISTS gudang;
CREATE SCHEMA IF NOT EXISTS mart;
COMMENT ON SCHEMA sumber IS 'Jendela ke data kasus (workbench_oltp). Hanya dibaca.';
COMMENT ON SCHEMA gudang IS 'Dimensi dan fakta buatan kelompok.';
COMMENT ON SCHEMA mart   IS 'Agregat dan view siap saji.';

-- Tabel asing yang kini terlihat dari gudang, satu per tabel sumber.
SELECT foreign_table_name AS tabel_asing
FROM   information_schema.foreign_tables
WHERE  foreign_table_schema = 'sumber'
ORDER  BY 1;
