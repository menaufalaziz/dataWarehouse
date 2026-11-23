"""Latihan 7.2 -- uji ambang identifikasi (0,80 / 0,88 / 0,95).

Membaca ketiga sumber pelanggan sekali, lalu menjalankan identifikasi tiga
kali dengan ambang berbeda. Tidak menulis ke gudang: audit_muat tidak
tersentuh.
"""
import os
import sys
from contextlib import closing

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import psycopg2
import psycopg2.extras
from dotenv import load_dotenv

import transform
from transform import bentuk_master, identifikasi_pelanggan, standardisasi

load_dotenv()

SQL = {
    "oltp":  "SELECT pelanggan_id::TEXT AS id_sumber, nama, kota, segmen "
             "FROM src_oltp.pelanggan",
    "barat": "SELECT cust_id::TEXT AS id_sumber, cust_name AS nama, "
             "city AS kota, NULL AS segmen FROM src_barat.customer",
    "timur": "SELECT pelanggan_id::TEXT AS id_sumber, nama, kota, "
             "NULL AS segmen FROM src_timur.pelanggan",
}

def baca_semua():
    conn = psycopg2.connect(
        host=os.environ["DW_HOST"], port=os.environ["DW_PORT"],
        dbname=os.environ["DW_NAME"], user=os.environ["DW_USER"],
        password=os.environ["DW_PASSWORD"],
    )
    hasil = []
    with closing(conn), closing(conn.cursor(
            cursor_factory=psycopg2.extras.RealDictCursor)) as cur:
        for sumber, sql in SQL.items():
            cur.execute(sql)
            for r in cur.fetchall():
                r = dict(r)
                r["sumber"] = sumber
                hasil.append(r)
    return standardisasi(hasil)

def jalankan(catatan, ambang):
    transform.AMBANG = ambang          # lebar zona ragu tetap 0,08
    peta, ragu = identifikasi_pelanggan(catatan)
    return peta, ragu, bentuk_master(catatan, peta)

if __name__ == "__main__":
    catatan = baca_semua()
    print(f"catatan pelanggan: {len(catatan)}\n")

    hasil = {}
    for ambang in (0.80, 0.88, 0.95):
        peta, ragu, master = jalankan(catatan, ambang)
        hasil[ambang] = (peta, ragu, master)
        print(f"AMBANG {ambang:.2f}: {len(master):>6} master, "
              f"{len(ragu):>4} pasangan ragu")

    # Pasangan yang tergabung di 0,80 tetapi terpisah di 0,95: catatan yang
    # master-nya berubah antara kedua jalan.
    peta80, peta95 = hasil[0.80][0], hasil[0.95][0]
    pecah = [(k, peta80[k], peta95[k]) for k in peta80
             if peta95[k] != peta80[k]]
    print(f"\ncatatan yang berpindah master 0,80 -> 0,95: {len(pecah)}")
    for (sumber, ids), m80, m95 in pecah[:10]:
        print(f"  {sumber:6} {ids:>8}  master 0,80={m80:<8} 0,95={m95}")
