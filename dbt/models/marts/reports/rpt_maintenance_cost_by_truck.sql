{{ config(materialized='view') }}

select
    'maintenance_cost_by_truck'::text as question_id,
    'What is the total maintenance cost for each truck?'::text as question,
    1::integer as section_order,
    'truck'::text as dimension_name,
    coalesce(t.unit_number, 'Unknown')::text as dimension_value,
    null::date as period_start,
    round(sum(m.total_cost), 2)::numeric as metric_value,
    'currency'::text as metric_unit
from {{ ref('stg_logistics_oltp__maintenance_records') }} as m
inner join {{ ref('dim_truck') }} as t
    on  t.truck_id = m.truck_id
    and m.maintenance_date >= t.valid_from
    and (t.valid_to is null or m.maintenance_date < t.valid_to)
group by t.unit_number
