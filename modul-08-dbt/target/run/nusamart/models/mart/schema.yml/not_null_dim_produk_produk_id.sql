
    
    select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
  
    
    



select produk_id
from "nusamart_dw"."dbt_mart"."dim_produk"
where produk_id is null



  
  
      
    ) dbt_internal_test