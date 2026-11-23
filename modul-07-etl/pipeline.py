"""Modul 07 -- orkestrasi pipeline ETL multi-sumber.

    python modul-07-etl/src/pipeline.py --batch 2024-06-15
    python modul-07-etl/src/pipeline.py --batch 2024-06-15   # jalan kedua: idempoten

Batas tanggung jawab tiap tahap dijaga dengan tegas:

    extract    menyalin sumber APA ADANYA
    transform  menstandardisasi satuan, kode, format, dan identitas
    load       memuat dimensi SCD-2 dan fakta

Godaan terbesar adalah membersihkan data pada tahap ekstraksi. Jangan. Begitu
data rusak tidak pernah sampai ke staging, kemampuan menghitung berapa banyak
yang rusak ikut hilang, dan rekonsiliasi Modul 10 tidak lagi mungkin.

Satu batch = satu tanggal SAMPAI-nya data. Sumber utama dan barat mencatat
transaksi pada hari terjadinya; sumber timur baru menerimanya sekitar tiga
hari kemudian, sehingga batch 2024-06-15 memuat transaksi timur yang terjadi
sekitar 2024-06-12. Karena itu fakta dihapus-lalu-dimuat menurut transaksi
yang ada di batch, bukan menurut tanggal_key.
"""

from __future__ import annotations

import argparse
import csv
import logging
import os
from contextlib import contextmanager
from datetime import date, datetime
from pathlib import Path

import psycopg2
import psycopg2.extras
from dotenv import load_dotenv

from transform import (bentuk_master, identifikasi_pelanggan, standardisasi,
                       standardisasi_penjualan)

load_dotenv()

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s  %(levelname)-7s %(message)s",
)
log = logging.getLogger("pipeline")

SUMBER = ["oltp", "barat", "timur"]

# =============================================================================
# Koneksi
# =============================================================================

def koneksi_gudang():
    """Kredensial dibaca dari .env, tidak pernah ditulis di dalam kode.

    DW_PASSWORD pada .env buatan Workbench sengaja kosong: libpq lalu membaca
    kata sandi dari PGPASSFILE yang disetel Terminal mata kuliah.
    """
    return psycopg2.connect(
        host=os.environ["DW_HOST"],
        port=os.environ["DW_PORT"],
        dbname=os.environ["DW_NAME"],
        user=os.environ["DW_USER"],
        password=os.environ["DW_PASSWORD"],
    )

@contextmanager
def transaksi(conn):
    """Satu blok kerja: commit bila selesai, rollback bila gagal."""
    try:
        yield conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor)
        conn.commit()
    except Exception:
        conn.rollback()
        raise

# =============================================================================
# Audit
# =============================================================================

def mulai_batch(conn, tanggal_batch: date) -> int:
    """Buat batch_id baru dan catat waktu mulainya."""
    with transaksi(conn) as cur:
        cur.execute(
            "SELECT COALESCE(MAX(batch_id), 0) + 1 AS id FROM gudang.audit_muat"
        )
        batch_id = cur.fetchone()["id"]
    log.info("batch %s dimulai untuk tanggal %s", batch_id, tanggal_batch)
    return batch_id

def catat_audit(conn, batch_id, tahap, sumber, dibaca, dimuat, unknown=0,
                mulai=None):
    with transaksi(conn) as cur:
        cur.execute(
            """
            INSERT INTO gudang.audit_muat (batch_id, tahap, sumber,
                   baris_dibaca, baris_dimuat, baris_unknown, mulai, selesai)
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
            ON CONFLICT (batch_id, tahap, sumber) DO UPDATE
              SET baris_dibaca  = EXCLUDED.baris_dibaca,
                  baris_dimuat  = EXCLUDED.baris_dimuat,
                  baris_unknown = EXCLUDED.baris_unknown,
                  selesai       = EXCLUDED.selesai
            """,
            (batch_id, tahap, sumber, dibaca, dimuat, unknown,
             mulai or datetime.now(), datetime.now()),
        )
    selisih = dibaca - dimuat
    if selisih:
        # Selisih bukan kegagalan, tetapi WAJIB dapat dijelaskan.
        log.warning("%s/%s: %s baris tidak dimuat -- jelaskan pada log-muat.md",
                    tahap, sumber, selisih)

# =============================================================================
# Extract
# =============================================================================

# Nama tabel dan kolom berbeda di setiap sumber. Perbedaan itu diselesaikan
# di sini, sekali, dengan query per sumber -- bukan dengan percabangan yang
# tersebar di seluruh pipeline. Nilainya dibiarkan apa adanya: kilogram tetap
# kilogram, BEV tetap BEV. ORDER BY membuat urutan pemrosesan tetap.
SQL_EKSTRAK = {
    "oltp": """
        SELECT p.produk_id::TEXT AS id_sumber, p.sku, p.nama_produk AS nama,
               p.berat_gram AS berat, k.kode_kategori
        FROM   src_oltp.produk p
        LEFT JOIN src_oltp.kategori k ON k.kategori_id = p.kategori_id
        ORDER  BY p.produk_id
    """,
    "barat": """
        SELECT i.item_code AS id_sumber, i.item_code AS sku,
               i.item_name AS nama, i.weight_kg AS berat,
               c.category_code AS kode_kategori,
               i.brand AS merek, i.unit AS satuan, i.unit_price AS harga
        FROM   src_barat.item i
        LEFT JOIN src_barat.item_category c ON c.category_id = i.category_id
        ORDER  BY i.item_code
    """,
    "timur": """
        SELECT p.produk_id::TEXT AS id_sumber, NULL AS sku,
               p.nama, p.berat_gram AS berat, k.kode AS kode_kategori,
               NULL AS merek, NULL AS satuan, p.harga
        FROM   src_timur.produk p
        LEFT JOIN src_timur.kategori k ON k.kategori_id = p.kategori_id
        ORDER  BY p.produk_id
    """,
}

SQL_EKSTRAK_PELANGGAN = {
    "oltp": """
        SELECT pelanggan_id::TEXT AS id_sumber, nama, kota, segmen
        FROM   src_oltp.pelanggan ORDER BY pelanggan_id
    """,
    "barat": """
        SELECT cust_id::TEXT AS id_sumber, cust_name AS nama, city AS kota,
               NULL AS segmen
        FROM   src_barat.customer ORDER BY cust_id
    """,
    "timur": """
        SELECT pelanggan_id::TEXT AS id_sumber, nama, kota, NULL AS segmen
        FROM   src_timur.pelanggan ORDER BY pelanggan_id
    """,
}

# Satu baris per baris struk. Rentang setengah terbuka [tanggal, tanggal + 1)
# supaya indeks sumber tetap terpakai dan tidak ada jam yang tercecer.
SQL_EKSTRAK_PENJUALAN = {
    "oltp": """
        SELECT t.transaksi_id, t.nomor_struk, t.toko_id,
               t.pelanggan_id::TEXT AS pelanggan_id_sumber,
               t.waktu_transaksi, t.metode_bayar, t.status,
               ti.produk_id::TEXT AS produk_id_sumber, ti.kuantitas,
               ti.harga_satuan, ti.diskon, ti.subtotal
        FROM   src_oltp.transaksi t
        JOIN   src_oltp.transaksi_item ti ON ti.transaksi_id = t.transaksi_id
        WHERE  t.waktu_transaksi >= %(tanggal)s
          AND  t.waktu_transaksi <  %(tanggal)s::DATE + 1
    """,
    "barat": """
        SELECT h.sales_id AS transaksi_id, h.receipt_no AS nomor_struk,
               h.store_id AS toko_id, h.cust_id::TEXT AS pelanggan_id_sumber,
               h.sales_ts AS waktu_transaksi, h.payment AS metode_bayar,
               h.sales_status AS status, l.item_code AS produk_id_sumber,
               l.qty AS kuantitas, l.unit_price AS harga_satuan,
               l.disc_amount AS diskon, l.line_total AS subtotal
        FROM   src_barat.sales_header h
        JOIN   src_barat.sales_line l ON l.sales_id = h.sales_id
        WHERE  h.sales_ts >= %(tanggal)s
          AND  h.sales_ts <  %(tanggal)s::DATE + 1
    """,
    # Timur: batch menurut dicatat_pada (saat data SAMPAI), bukan waktu.
    "timur": """
        SELECT t.transaksi_id, t.no_struk AS nomor_struk, t.toko_id,
               t.pelanggan_id::TEXT AS pelanggan_id_sumber,
               t.waktu AS waktu_transaksi, t.bayar AS metode_bayar, t.status,
               b.produk_id::TEXT AS produk_id_sumber, b.jumlah AS kuantitas,
               b.harga AS harga_satuan, b.potongan AS diskon,
               b.total_baris AS subtotal
        FROM   src_timur.transaksi t
        JOIN   src_timur.transaksi_baris b ON b.transaksi_id = t.transaksi_id
        WHERE  t.dicatat_pada >= %(tanggal)s
          AND  t.dicatat_pada <  %(tanggal)s::DATE + 1
    """,
}

def ekstrak(conn, batch_id, tahap, sql_per_sumber, param=None) -> list[dict]:
    """Baca ketiga sumber apa adanya dan catat jumlahnya pada audit."""
    semua = []
    for sumber in SUMBER:
        mulai = datetime.now()
        with transaksi(conn) as cur:
            cur.execute(sql_per_sumber[sumber], param)
            baris = cur.fetchall()
        for b in baris:
            b = dict(b)
            b["sumber"] = sumber
            semua.append(b)
        catat_audit(conn, batch_id, tahap, sumber, len(baris), len(baris),
                    mulai=mulai)
        log.info("%s %-6s: %s baris", tahap, sumber, len(baris))
    return semua

# =============================================================================
# Load
# =============================================================================

def isi_staging(cur, tabel, kolom, baris):
    """Staging dikosongkan lalu diisi: menjalankan ulang tidak menumpuk."""
    cur.execute(f"TRUNCATE {tabel}")
    psycopg2.extras.execute_values(
        cur, f"INSERT INTO {tabel} ({', '.join(kolom)}) VALUES %s",
        [tuple(b[k] for k in kolom) for b in baris], page_size=5000)

# SCD-2 dua langkah, sama dengan Modul 3: tutup versi kini yang atributnya
# BENAR-BENAR berubah (IS DISTINCT FROM, bukan <>), lalu buka versi baru bagi
# yang belum punya versi kini. Versi pertama berlaku sejak awal data.
SQL_SCD2_PRODUK = """
UPDATE gudang.dim_produk d
SET    selesai_berlaku = %(tanggal)s, baris_kini = FALSE
FROM   staging.produk_sumber s
WHERE  d.produk_id = s.produk_id AND d.baris_kini
  AND  (d.nama_produk IS DISTINCT FROM s.nama_produk
     OR d.merek       IS DISTINCT FROM s.merek
     OR d.kategori    IS DISTINCT FROM s.kategori
     OR d.satuan      IS DISTINCT FROM s.satuan
     OR d.berat_gram  IS DISTINCT FROM s.berat_gram
     OR d.harga_jual  IS DISTINCT FROM s.harga_jual);

INSERT INTO gudang.dim_produk (
  produk_id, sku, nama_produk, merek, kategori, satuan, berat_gram,
  harga_jual, mulai_berlaku, selesai_berlaku, baris_kini, versi, sumber_asal)
SELECT s.produk_id, s.sku, s.nama_produk, s.merek, s.kategori, s.satuan,
       s.berat_gram, s.harga_jual,
       CASE WHEN v.versi IS NULL THEN DATE '2020-01-01' ELSE %(tanggal)s END,
       DATE '9999-12-31', TRUE, COALESCE(v.versi, 0) + 1, s.sumber_asal
FROM   staging.produk_sumber s
LEFT JOIN LATERAL (SELECT MAX(d.versi) AS versi FROM gudang.dim_produk d
                   WHERE d.produk_id = s.produk_id) v ON TRUE
WHERE  NOT EXISTS (SELECT 1 FROM gudang.dim_produk d
                   WHERE d.produk_id = s.produk_id AND d.baris_kini);
"""

SQL_SCD2_PELANGGAN = """
UPDATE gudang.dim_pelanggan d
SET    selesai_berlaku = %(tanggal)s, baris_kini = FALSE
FROM   staging.pelanggan_master s
WHERE  d.pelanggan_id = s.pelanggan_id AND d.baris_kini
  AND  (d.nama        IS DISTINCT FROM s.nama
     OR d.kota        IS DISTINCT FROM s.kota
     OR d.segmen      IS DISTINCT FROM s.segmen
     OR d.sumber_asal IS DISTINCT FROM s.sumber_asal);

INSERT INTO gudang.dim_pelanggan (
  pelanggan_id, nama, kota, segmen, sumber_asal,
  mulai_berlaku, selesai_berlaku, baris_kini, versi)
SELECT s.pelanggan_id, s.nama, s.kota, s.segmen, s.sumber_asal,
       CASE WHEN v.versi IS NULL THEN DATE '2020-01-01' ELSE %(tanggal)s END,
       DATE '9999-12-31', TRUE, COALESCE(v.versi, 0) + 1
FROM   staging.pelanggan_master s
LEFT JOIN LATERAL (SELECT MAX(d.versi) AS versi FROM gudang.dim_pelanggan d
                   WHERE d.pelanggan_id = s.pelanggan_id) v ON TRUE
WHERE  NOT EXISTS (SELECT 1 FROM gudang.dim_pelanggan d
                   WHERE d.pelanggan_id = s.pelanggan_id AND d.baris_kini);
"""

def muat_dimensi(conn, batch_id, tanggal_batch, produk, master):
    """Produk kedua sumber baru dan pelanggan master, keduanya SCD-2.

    Produk sumber utama sudah dimuat Modul 2-3 dengan aturan SCD-2-nya
    sendiri (termasuk skenario perubahan harga), jadi tidak disentuh di sini.
    """
    mulai = datetime.now()
    baru = [p for p in produk if p["sumber"] != "oltp"]
    with transaksi(conn) as cur:
        cur.execute("SELECT kode_kategori, nama_kategori FROM staging.staging_kategori")
        nama_kategori = {r["kode_kategori"]: r["nama_kategori"] for r in cur.fetchall()}
        for p in baru:
            p["produk_id"] = p["kunci"]
            p["sku"] = p["sku"] or f"{p['sumber'].upper()}-{p['id_sumber']}"
            p["nama_produk"] = p["nama"]
            p["kategori"] = nama_kategori.get(p["kode_kategori"])
            p["harga_jual"] = p["harga"]
            p["sumber_asal"] = p["sumber"]
        isi_staging(cur, "staging.produk_sumber",
                    ["produk_id", "sku", "nama_produk", "merek", "kategori",
                     "satuan", "berat_gram", "harga_jual", "sumber_asal"], baru)
        cur.execute(SQL_SCD2_PRODUK, {"tanggal": tanggal_batch})
        cur.execute("""
            SELECT sumber_asal, COUNT(*) AS n FROM gudang.dim_produk
            WHERE  baris_kini AND sumber_asal <> 'oltp' GROUP BY 1""")
        per_sumber = {r["sumber_asal"]: r["n"] for r in cur.fetchall()}
    for sumber in ("barat", "timur"):
        dibaca = sum(1 for p in baru if p["sumber"] == sumber)
        catat_audit(conn, batch_id, "load_produk", sumber, dibaca,
                    per_sumber.get(sumber, 0), mulai=mulai)

    mulai = datetime.now()
    with transaksi(conn) as cur:
        isi_staging(cur, "staging.pelanggan_master",
                    ["pelanggan_id", "nama", "kota", "segmen", "sumber_asal"],
                    master)
        cur.execute(SQL_SCD2_PELANGGAN, {"tanggal": tanggal_batch})
        cur.execute("SELECT COUNT(*) AS n FROM gudang.dim_pelanggan "
                    "WHERE baris_kini AND pelanggan_id <> -1")
        kini = cur.fetchone()["n"]
    catat_audit(conn, batch_id, "load_pelanggan", "gabungan", len(master), kini,
                mulai=mulai)
    log.info("dimensi: %s produk baru, %s pelanggan master", len(baru), kini)

SQL_MUAT_FAKTA = """
CREATE TEMP TABLE calon_fakta ON COMMIT DROP AS
SELECT dt.tanggal_key,
       COALESCE(dp.produk_key, -1)     AS produk_key,   -- baris unknown, bukan NULL
       COALESCE(dtk.toko_key, -1)      AS toko_key,
       COALESCE(dpl.pelanggan_key, -1) AS pelanggan_key,
       COALESCE(fl.flag_key, -1)       AS flag_key,
       s.nomor_struk, s.transaksi_id, s.kuantitas, s.harga_satuan,
       s.diskon, s.subtotal, s.sumber AS sumber_asal, s.jenis_pembeli
FROM       staging.penjualan_gabungan s
JOIN       gudang.dim_tanggal dt ON dt.tanggal = s.waktu_transaksi::DATE
-- LEFT JOIN, bukan JOIN: baris tanpa pasangan harus tetap masuk
LEFT JOIN  gudang.dim_produk dp
       ON  dp.produk_id = s.produk_id
       AND s.waktu_transaksi::DATE >= dp.mulai_berlaku
       AND s.waktu_transaksi::DATE <  dp.selesai_berlaku
LEFT JOIN  gudang.dim_pelanggan dpl
       ON  dpl.pelanggan_id = s.pelanggan_master_id
       AND s.waktu_transaksi::DATE >= dpl.mulai_berlaku
       AND s.waktu_transaksi::DATE <  dpl.selesai_berlaku
LEFT JOIN  gudang.dim_toko dtk ON dtk.toko_id = s.toko_id
LEFT JOIN  gudang.dim_transaksi_flag fl
       ON  fl.metode_bayar  = s.metode_bayar
       AND fl.status        = s.status
       AND fl.jenis_pembeli = s.jenis_pembeli
WHERE  s.batch_id = %(batch)s
  AND  s.status <> 'BATAL';

-- Aturan Modul 5: baris yang melanggar CHECK disimpan di karantina.
INSERT INTO karantina.fakta_penjualan_ditolak (
  tanggal_key, produk_key, toko_key, nomor_struk, transaksi_id, kuantitas,
  harga_satuan, diskon, subtotal, flag_key, pelanggan_key, sumber_asal,
  alasan, ditolak_pada)
SELECT tanggal_key, produk_key, toko_key, nomor_struk, transaksi_id, kuantitas,
       harga_satuan, diskon, subtotal, flag_key, pelanggan_key, sumber_asal,
       CONCAT_WS('; ',
         CASE WHEN kuantitas <= 0    THEN 'kuantitas tidak positif' END,
         CASE WHEN harga_satuan <= 0 THEN 'harga satuan tidak positif' END,
         CASE WHEN diskon < 0        THEN 'diskon negatif' END,
         CASE WHEN diskon > kuantitas * harga_satuan
                                     THEN 'diskon melebihi nilai baris' END),
       now()
FROM   calon_fakta
WHERE  kuantitas <= 0 OR harga_satuan <= 0 OR diskon < 0
    OR diskon > kuantitas * harga_satuan;

INSERT INTO gudang.fakta_penjualan (
  tanggal_key, produk_key, toko_key, pelanggan_key, flag_key, nomor_struk,
  transaksi_id, kuantitas, harga_satuan, diskon, subtotal, sumber_asal)
SELECT tanggal_key, produk_key, toko_key, pelanggan_key, flag_key, nomor_struk,
       transaksi_id, kuantitas, harga_satuan, diskon, subtotal, sumber_asal
FROM   calon_fakta
WHERE  NOT (kuantitas <= 0 OR harga_satuan <= 0 OR diskon < 0
            OR diskon > kuantitas * harga_satuan);

-- Pembeli umum (tanpa kartu anggota) memang menunjuk pelanggan -1; yang
-- dihitung unknown hanyalah kunci yang SEHARUSNYA menemukan pasangan.
SELECT sumber_asal AS sumber,
       COUNT(*) AS dimuat,
       COUNT(*) FILTER (WHERE produk_key = -1 OR toko_key = -1 OR flag_key = -1
                        OR (jenis_pembeli = 'anggota' AND pelanggan_key = -1)) AS unknown
FROM   calon_fakta
WHERE  NOT (kuantitas <= 0 OR harga_satuan <= 0 OR diskon < 0
            OR diskon > kuantitas * harga_satuan)
GROUP  BY 1;
"""

def muat_fakta(conn, batch_id, penjualan, peta):
    """Muat fakta untuk satu batch.

    staging.penjualan_gabungan menampung SELURUH baris struk yang pernah
    dimuat, dari ketiga sumber; Modul 8 membangun ulang fakta darinya.

    IDEMPOTENSI: transaksi batch ini dihapus lebih dahulu dari staging, fakta,
    dan karantina -- menurut sumber, transaksi_id, dan tanggal_key-nya --
    sebelum dimuat ulang. Tanpa langkah ini, menjalankan pipeline dua kali
    melipatgandakan measure. Menghapus menurut tanggal_key = tanggal batch
    TIDAK cukup: transaksi timur batch ini terjadi tiga hari sebelumnya.

    KETERLAMBATAN: pencarian dimensi memakai rentang tanggal TRANSAKSI, bukan
    baris_kini. Transaksi yang datang terlambat tiga hari tetap menunjuk versi
    dimensi yang berlaku saat ia terjadi.

    UNKNOWN: LEFT JOIN dengan COALESCE(..., -1). Baris tanpa pasangan dimensi
    tetap masuk dan menunjuk baris unknown -- bukan dibuang, bukan NULL.
    """
    mulai = datetime.now()
    for b in penjualan:
        b["batch_id"] = batch_id
        pid = b["pelanggan_id_sumber"]
        b["jenis_pembeli"] = "umum" if pid is None else "anggota"
        b["pelanggan_master_id"] = None if pid is None else peta.get((b["sumber"], pid))
    kolom = ["batch_id", "sumber", "transaksi_id", "nomor_struk", "toko_id",
             "pelanggan_master_id", "jenis_pembeli", "waktu_transaksi",
             "metode_bayar", "status", "produk_id", "kuantitas",
             "harga_satuan", "diskon", "subtotal"]
    with transaksi(conn) as cur:
        cur.execute("CREATE TEMP TABLE batch_penjualan "
                    "(LIKE staging.penjualan_gabungan) ON COMMIT DROP")
        psycopg2.extras.execute_values(
            cur, f"INSERT INTO batch_penjualan ({', '.join(kolom)}) VALUES %s",
            [tuple(b[k] for k in kolom) for b in penjualan], page_size=5000)
        cur.execute("""
            CREATE TEMP TABLE kunci_batch ON COMMIT DROP AS
            SELECT DISTINCT sumber, transaksi_id,
                   TO_CHAR(waktu_transaksi, 'YYYYMMDD')::INTEGER AS tanggal_key
            FROM   batch_penjualan""")
        cur.execute("""
            DELETE FROM staging.penjualan_gabungan g USING kunci_batch k
            WHERE  g.sumber = k.sumber AND g.transaksi_id = k.transaksi_id""")
        dihapus = {"staging": cur.rowcount}
        for nama, tabel in (("fakta", "gudang.fakta_penjualan"),
                            ("karantina", "karantina.fakta_penjualan_ditolak")):
            cur.execute(f"""
                DELETE FROM {tabel} f USING kunci_batch k
                WHERE  f.sumber_asal = k.sumber AND f.transaksi_id = k.transaksi_id
                  AND  f.tanggal_key = k.tanggal_key""")
            dihapus[nama] = cur.rowcount
        log.info("hapus-lalu-muat: baris lama dihapus %s", dihapus)
        cur.execute("INSERT INTO staging.penjualan_gabungan SELECT * FROM batch_penjualan")
        cur.execute(SQL_MUAT_FAKTA, {"batch": batch_id})
        hasil = {r["sumber"]: r for r in cur.fetchall()}

    for sumber in SUMBER:
        dibaca = sum(1 for b in penjualan if b["sumber"] == sumber)
        r = hasil.get(sumber, {"dimuat": 0, "unknown": 0})
        catat_audit(conn, batch_id, "load_fakta", sumber, dibaca, r["dimuat"],
                    r["unknown"], mulai=mulai)
        log.info("load_fakta %-6s: %s dibaca, %s dimuat, %s unknown",
                 sumber, dibaca, r["dimuat"], r["unknown"])

# =============================================================================
# Orkestrasi
# =============================================================================

def jalankan(tanggal_batch: date, keluaran: Path) -> None:
    conn = koneksi_gudang()
    try:
        batch_id = mulai_batch(conn, tanggal_batch)
        param = {"tanggal": tanggal_batch}

        produk = standardisasi(ekstrak(conn, batch_id, "extract_produk", SQL_EKSTRAK))
        pelanggan = standardisasi(
            ekstrak(conn, batch_id, "extract_pelanggan", SQL_EKSTRAK_PELANGGAN))
        penjualan = standardisasi_penjualan(
            ekstrak(conn, batch_id, "extract_penjualan", SQL_EKSTRAK_PENJUALAN, param))

        peta, ragu = identifikasi_pelanggan(pelanggan)
        master = bentuk_master(pelanggan, peta)
        log.info("identifikasi: %s catatan -> %s pelanggan master",
                 len(peta), len(master))

        # Pipeline yang tidak pernah ragu hampir pasti ambangnya terlalu
        # longgar. Jumlah baris berkas ini adalah bagian dari laporan.
        if ragu:
            keluaran.parent.mkdir(parents=True, exist_ok=True)
            with keluaran.open("w", newline="", encoding="utf-8") as f:
                w = csv.DictWriter(f, fieldnames=list(ragu[0].keys()))
                w.writeheader()
                w.writerows(ragu)
            log.warning("%s pasangan di zona ragu -> %s", len(ragu), keluaran)

        muat_dimensi(conn, batch_id, tanggal_batch, produk, master)
        muat_fakta(conn, batch_id, penjualan, peta)

        log.info("batch %s selesai", batch_id)
    finally:
        conn.close()

def main() -> None:
    p = argparse.ArgumentParser(description="Pipeline ETL NusaMart multi-sumber")
    p.add_argument("--batch", required=True,
                   help="tanggal batch, format YYYY-MM-DD")
    p.add_argument("--tinjau", default="modul-07-etl/tinjau-manual.csv",
                   help="berkas keluaran pasangan yang perlu ditinjau manusia")
    a = p.parse_args()
    jalankan(date.fromisoformat(a.batch), Path(a.tinjau))

if __name__ == "__main__":
    main()
