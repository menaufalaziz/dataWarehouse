select
  count(*) AS jumlah_hari,
  MIN(tanggal) AS mulai,
  MAX(tanggal) AS selesai,
  count(DISTINCT tahun) as jumlah_tahun,
  count(*) filter (
    where
      akhir_pekan
  ) As jumlah_akhir_pekan
from
  dim_tanggal;
