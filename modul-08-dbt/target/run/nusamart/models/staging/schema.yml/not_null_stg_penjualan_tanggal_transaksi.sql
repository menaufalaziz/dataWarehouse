
    
    select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
  
    
    



select tanggal_transaksi
from "nusamart_dw"."dbt_staging"."stg_penjualan"
where tanggal_transaksi is null



  
  
      
    ) dbt_internal_test