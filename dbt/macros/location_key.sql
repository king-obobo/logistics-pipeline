{# Same key logic is used by dim_location and by every fact that has a city/state pair #}
{% macro location_key(city_column, state_column) -%}
case
    when {{ city_column }} is null and {{ state_column }} is null then '-1'
    else {{ dbt_utils.generate_surrogate_key([
        "lower(trim(" ~ city_column ~ "))",
        "upper(trim(" ~ state_column ~ "))"
    ]) }}
end
{%- endmacro %}
