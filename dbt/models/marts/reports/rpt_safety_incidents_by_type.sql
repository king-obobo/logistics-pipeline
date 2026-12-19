{{ config(materialized='view') }}

select
    'safety_incidents_by_type'::text as question_id,
    'How many safety incidents occurred by incident type?'::text as question,
    1::integer as section_order,
    'incident_type'::text as dimension_name,
    coalesce(incident_type, 'unknown')::text as dimension_value,
    null::date as period_start,
    count(*)::numeric as metric_value,
    'incidents'::text as metric_unit
from {{ ref('stg_logistics_oltp__safety_incidents') }}
group by coalesce(incident_type, 'unknown')
