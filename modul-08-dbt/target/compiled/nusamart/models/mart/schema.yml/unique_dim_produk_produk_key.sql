
    
    

select
    produk_key as unique_field,
    count(*) as n_records

from "nusamart_dw"."dbt_mart"."dim_produk"
where produk_key is not null
group by produk_key
having count(*) > 1


