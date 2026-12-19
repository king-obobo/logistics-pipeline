{{ config(materialized='view') }}

select
    'monthly_total_revenue'::text as question_id,
    'How does total load revenue trend by month?'::text as question,
    1::integer as section_order,
    'month'::text as dimension_name,
    to_char(date_trunc('month', load_date), 'YYYY-MM')::text as dimension_value,
    date_trunc('month', load_date)::date as period_start,
    round(sum(total_revenue), 2)::numeric as metric_value,
    'currency'::text as metric_unit
from {{ ref('fct_loads') }}
group by date_trunc('month', load_date)
