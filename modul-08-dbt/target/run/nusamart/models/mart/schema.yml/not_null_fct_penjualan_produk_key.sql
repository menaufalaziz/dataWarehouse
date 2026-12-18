
    
    select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
  
    
    



select produk_key
from "nusamart_dw"."dbt_mart"."fct_penjualan"
where produk_key is null



  
  
      
    ) dbt_internal_test