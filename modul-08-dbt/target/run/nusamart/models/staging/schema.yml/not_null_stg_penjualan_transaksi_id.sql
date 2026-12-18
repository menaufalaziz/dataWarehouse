
    
    select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
  
    
    



select transaksi_id
from "nusamart_dw"."dbt_staging"."stg_penjualan"
where transaksi_id is null



  
  
      
    ) dbt_internal_test