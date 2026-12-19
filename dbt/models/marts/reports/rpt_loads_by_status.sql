{{ config(materialized='view') }}

select
    'loads_by_status'::text as question_id,
    'How many loads are in each status?'::text as question,
    1::integer as section_order,
    'load_status'::text as dimension_name,
    coalesce(load_status, 'unknown')::text as dimension_value,
    null::date as period_start,
    count(*)::numeric as metric_value,
    'loads'::text as metric_unit
from {{ ref('stg_logistics_oltp__loads') }}
group by coalesce(load_status, 'unknown')
