
    
    select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
  
    
    



select toko_id
from "nusamart_dw"."dbt_staging"."stg_toko"
where toko_id is null



  
  
      
    ) dbt_internal_test