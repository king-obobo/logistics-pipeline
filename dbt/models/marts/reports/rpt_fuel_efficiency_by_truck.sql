{{ config(materialized='view') }}

select
    'fuel_efficiency_by_truck'::text as question_id,
    'How fuel efficient is each truck, weighted by trip distance and fuel used?'::text as question,
    1::integer as section_order,
    'truck'::text as dimension_name,
    coalesce(t.unit_number, 'Unknown')::text as dimension_value,
    null::date as period_start,
    round(
        sum(f.actual_distance_miles) / nullif(sum(f.fuel_gallons_used), 0),
        2
    )::numeric as metric_value,
    'miles_per_gallon'::text as metric_unit
from {{ ref('fct_trips') }} as f
inner join {{ ref('dim_truck') }} as t
    on t.truck_key = f.truck_key
where f.actual_distance_miles is not null
    and f.fuel_gallons_used > 0
group by t.unit_number
