
    
    

select
    audit_key as unique_field,
    count(*) as n_records

from "nusamart_dw"."dbt_mart"."dim_audit"
where audit_key is not null
group by audit_key
having count(*) > 1


