{# yyyymmdd integer key, -1 (unknown member of dim_date) when the date is null #}
{% macro date_key(column) -%}
coalesce(to_char({{ column }}, 'YYYYMMDD')::int, -1)
{%- endmacro %}
