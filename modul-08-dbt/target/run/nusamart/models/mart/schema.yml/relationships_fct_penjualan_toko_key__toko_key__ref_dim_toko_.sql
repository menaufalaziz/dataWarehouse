
    
    select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
  
    
    

with child as (
    select toko_key as from_field
    from "nusamart_dw"."dbt_mart"."fct_penjualan"
    where toko_key is not null
),

parent as (
    select toko_key as to_field
    from "nusamart_dw"."dbt_mart"."dim_toko"
)

select
    from_field

from child
left join parent
    on child.from_field = parent.to_field

where parent.to_field is null



  
  
      
    ) dbt_internal_test