
    
    

select
    toko_key as unique_field,
    count(*) as n_records

from "nusamart_dw"."dbt_mart"."dim_toko"
where toko_key is not null
group by toko_key
having count(*) > 1


