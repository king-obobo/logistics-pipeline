{{ config(materialized='view') }}

select
    'average_late_minutes_by_event_type'::text as question_id,
    'How many minutes late are completed delivery events on average by event type?'::text as question,
    1::integer as section_order,
    'event_type'::text as dimension_name,
    coalesce(event_type, 'unknown')::text as dimension_value,
    null::date as period_start,
    round(avg(greatest(minutes_late, 0)), 2)::numeric as metric_value,
    'minutes'::text as metric_unit
from {{ ref('fct_delivery_events') }}
where actual_datetime is not null
group by coalesce(event_type, 'unknown')
