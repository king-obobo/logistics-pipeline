{{ config(materialized='view') }}

select
    'revenue_by_route'::text as question_id,
    'Which routes generate the most total load revenue?'::text as question,
    1::integer as section_order,
    'route'::text as dimension_name,
    case
        when r.route_key = '-1' then 'Unknown'
        else concat_ws(
            ' -> ',
            concat_ws(', ', r.origin_city, r.origin_state),
            concat_ws(', ', r.destination_city, r.destination_state)
        )
    end::text as dimension_value,
    null::date as period_start,
    round(sum(l.total_revenue), 2)::numeric as metric_value,
    'currency'::text as metric_unit
from {{ ref('fct_loads') }} as l
inner join {{ ref('dim_route') }} as r
    on r.route_key = l.route_key
group by
    r.route_key,
    r.origin_city,
    r.origin_state,
    r.destination_city,
    r.destination_state
