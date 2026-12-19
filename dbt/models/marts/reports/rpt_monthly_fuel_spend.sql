{{ config(materialized='view') }}

select
    'monthly_fuel_spend'::text as question_id,
    'How much was spent on fuel by purchase month?'::text as question,
    1::integer as section_order,
    'month'::text as dimension_name,
    to_char(date_trunc('month', purchase_date), 'YYYY-MM')::text as dimension_value,
    date_trunc('month', purchase_date)::date as period_start,
    round(sum(total_cost), 2)::numeric as metric_value,
    'currency'::text as metric_unit
from {{ ref('fct_fuel_purchases') }}
group by date_trunc('month', purchase_date)
