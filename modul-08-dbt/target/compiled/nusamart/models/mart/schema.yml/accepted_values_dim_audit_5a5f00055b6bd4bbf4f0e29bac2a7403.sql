
    
    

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


