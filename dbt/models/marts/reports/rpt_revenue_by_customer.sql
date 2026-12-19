{{ config(materialized='view') }}

select
    'revenue_by_customer'::text as question_id,
    'Which customers generate the most total load revenue?'::text as question,
    1::integer as section_order,
    'customer'::text as dimension_name,
    c.customer_name::text as dimension_value,
    null::date as period_start,
    round(sum(l.total_revenue), 2)::numeric as metric_value,
    'currency'::text as metric_unit
from {{ ref('fct_loads') }} as l
inner join {{ ref('dim_customer') }} as c
    on c.customer_key = l.customer_key
group by c.customer_name
