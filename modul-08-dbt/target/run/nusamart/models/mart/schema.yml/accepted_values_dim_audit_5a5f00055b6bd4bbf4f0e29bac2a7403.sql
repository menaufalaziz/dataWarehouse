
    
    select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
  
    
    

with all_values as (

    select
        status_mutu as value_field,
        count(*) as n_records

    from "nusamart_dw"."dbt_mart"."dim_audit"
    group by status_mutu

)

select *
from all_values
where value_field not in (
    'lengkap','ada selisih','gagal','tidak diketahui'
)



  
  
      
    ) dbt_internal_test