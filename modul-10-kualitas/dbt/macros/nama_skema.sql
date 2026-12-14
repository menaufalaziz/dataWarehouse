{#
  Macro: generate_schema_name
  ---------------------------
  Bawaan dbt menyambung schema target dengan schema kustom, sehingga model
  staging (+schema: staging) masuk dbt_mart_staging. Macro ini membentuk
  dbt_<schema kustom>: staging masuk dbt_staging, sedangkan model tanpa schema
  kustom tetap di schema target, dbt_mart.
#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name is none -%}
        {{ target.schema }}
    {%- else -%}
        dbt_{{ custom_schema_name | trim }}
    {%- endif -%}
{%- endmacro %}
