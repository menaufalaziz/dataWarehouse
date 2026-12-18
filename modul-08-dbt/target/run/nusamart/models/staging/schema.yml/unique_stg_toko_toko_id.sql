
    
    select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
  
    
    

select
    toko_id as unique_field,
    count(*) as n_records

from "nusamart_dw"."dbt_staging"."stg_toko"
where toko_id is not null
group by toko_id
having count(*) > 1



  
  
      
    ) dbt_internal_test