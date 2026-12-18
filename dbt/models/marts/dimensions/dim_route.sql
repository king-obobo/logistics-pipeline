-- SCD Type 1 (overwrite).

select
    {{ dbt_utils.generate_surrogate_key(['route_id']) }}    as route_key,
    route_id,
    origin_city,
    origin_state,
    destination_city,
    destination_state,
    typical_distance_miles,
    typical_transit_days,
    base_rate_per_mile,
    fuel_surcharge_rate
from {{ ref('stg_logistics_oltp__routes') }}

union all

select '-1', '-1', null, null, null, null, null, null, null, null
