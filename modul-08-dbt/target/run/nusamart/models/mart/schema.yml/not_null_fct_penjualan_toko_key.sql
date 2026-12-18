
    
    select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
  
    
    



select toko_key
from "nusamart_dw"."dbt_mart"."fct_penjualan"
where toko_key is null



  
  
      
    ) dbt_internal_test