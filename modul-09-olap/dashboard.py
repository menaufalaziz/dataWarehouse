"""Dashboard NusaMart: empat chart studi kasus Modul 9 dari dataset CSV.

Dataset dibentuk oleh dataset-dashboard.sql. Modul ini hanya membaca CSV,
sehingga setiap angka pada chart dapat ditelusuri ke query dataset-nya.
"""

from pathlib import Path

import matplotlib.pyplot as plt
import pandas as pd

DATA = Path(__file__).resolve().parent

DESKRIPSI = {
    1: "Nilai penjualan periode terpilih. Sumber: SUM(subtotal) "
       "gudang.fakta_penjualan lewat mart.v_penjualan_bulanan.",
    2: "Tren nilai penjualan bulanan per kategori. Sumber: "
       "gudang.fakta_penjualan lewat mart.v_penjualan_bulanan.",
    3: "Sepuluh produk dengan nilai penjualan tertinggi pada tahun periode. "
       "Sumber: gudang.fakta_penjualan.",
    4: "Kategori dengan perputaran stok terendah. Sumber: drill-across "
       "fakta_penjualan dan fakta_persediaan_harian "
       "(mart.v_penjualan_lawan_persediaan).",
}


def _baca(nama: str) -> pd.DataFrame:
    return pd.read_csv(DATA / nama)


def _miliar(nilai: float) -> str:
    return f"Rp{nilai / 1e9:,.2f} miliar".replace(",", "_").replace(".", ",").replace("_", ".")


def _saring(df: pd.DataFrame, periode, provinsi) -> pd.DataFrame:
    awal, akhir = periode
    df = df[(df["tahun_bulan"] >= awal) & (df["tahun_bulan"] <= akhir)]
    if provinsi is not None:
        df = df[df["provinsi"] == provinsi]
    return df


def bangun(periode=(202401, 202412), provinsi=None, simpan=None) -> dict:
    """Gambar keempat chart dengan filter periode (tahun_bulan awal, akhir)
    dan provinsi (None berarti seluruh Indonesia). Kembalikan angka yang
    ditampilkan agar dapat dicocokkan dengan query dataset."""
    bulanan = _saring(_baca("ds-penjualan-bulanan.csv"), periode, provinsi)
    stok = _saring(_baca("ds-penjualan-persediaan.csv"), periode, provinsi)
    teratas = _baca("ds-produk-teratas.csv")
    tahun = periode[1] // 100
    wilayah = provinsi or "SELURUH INDONESIA"
    teratas = teratas[(teratas["tahun"] == tahun) & (teratas["wilayah"] == wilayah)]

    total = float(bulanan["nilai_penjualan"].sum())
    tren = bulanan.pivot_table(index="tahun_bulan", columns="kategori",
                               values="nilai_penjualan", aggfunc="sum")
    tabel = (stok.groupby("kategori")
                 .agg(nilai_penjualan=("nilai_penjualan", "sum"),
                      unit_terjual=("unit_terjual", "sum"),
                      rata_saldo=("rata_saldo", "mean"),
                      perputaran=("perputaran", "mean"))
                 .sort_values("perputaran"))

    judul = f"{wilayah}, {periode[0]}–{periode[1]}"
    fig, ax = plt.subplots(2, 2, figsize=(15, 10))
    fig.suptitle(f"Dashboard Penjualan NusaMart — {judul}", fontsize=15)

    a = ax[0, 0]
    a.axis("off")
    a.text(0.5, 0.55, _miliar(total), ha="center", va="center", fontsize=30)
    a.set_title("1. Nilai penjualan (rupiah)")
    a.text(0.5, 0.1, DESKRIPSI[1], ha="center", fontsize=8, wrap=True)

    a = ax[0, 1]
    (tren / 1e9).plot(ax=a, marker="o")
    a.set_title("2. Tren penjualan per kategori (miliar rupiah)")
    a.set_xlabel("tahun_bulan")
    a.set_ylabel("miliar rupiah")
    a.ticklabel_format(axis="x", style="plain", useOffset=False)
    a.legend(fontsize=8)

    a = ax[1, 0]
    urut = teratas.sort_values("peringkat", ascending=False)
    a.barh(urut["nama_produk"], urut["nilai_penjualan"] / 1e6)
    a.set_title(f"3. Produk terlaris {wilayah} {tahun} (juta rupiah)")
    a.set_xlabel("juta rupiah")
    a.tick_params(axis="y", labelsize=8)

    a = ax[1, 1]
    a.axis("off")
    tampil = tabel.round({"nilai_penjualan": 0, "unit_terjual": 0,
                          "rata_saldo": 2, "perputaran": 2})
    a.table(cellText=tampil.values, colLabels=list(tampil.columns),
            rowLabels=list(tampil.index), loc="center")
    a.set_title("4. Perputaran stok per kategori (terendah di atas)")

    for i, a in zip((2, 3, 4), (ax[0, 1], ax[1, 0], ax[1, 1])):
        a.annotate(DESKRIPSI[i], (0, -0.2), xycoords="axes fraction", fontsize=8)
    fig.tight_layout()
    if simpan:
        fig.savefig(simpan, dpi=110)

    return {"total": total, "tren": tren, "teratas": teratas, "tabel": tabel,
            "gambar": fig}