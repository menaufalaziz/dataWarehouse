
    
    

with all_values as (

    select
        sistem_asal as value_field,
        count(*) as n_records

    from "nusamart_dw"."dbt_mart"."fct_penjualan"
    group by sistem_asal

)

select *
from all_values
where value_field not in (
    'oltp','barat','timur'
)


