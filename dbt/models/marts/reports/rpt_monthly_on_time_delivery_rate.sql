{{ config(materialized='view') }}

select
    'monthly_on_time_delivery_rate'::text as question_id,
    'What percentage of delivery events are on time by scheduled month?'::text as question,
    1::integer as section_order,
    'month'::text as dimension_name,
    to_char(date_trunc('month', scheduled_datetime), 'YYYY-MM')::text as dimension_value,
    date_trunc('month', scheduled_datetime)::date as period_start,
    round(avg(on_time_count) * 100, 2)::numeric as metric_value,
    'percent'::text as metric_unit
from {{ ref('fct_delivery_events') }}
where on_time_count is not null
group by date_trunc('month', scheduled_datetime)
