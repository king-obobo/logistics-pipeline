{{
    config(
        incremental_strategy='microbatch',
        unique_key='load_id',
        event_time='load_date',
        batch_size='month',
        lookback=2,
        begin=var('fact_begin'),
        on_schema_change='append_new_columns'
    )
}}

-- Grain: one row per load.
-- stg_logistics_oltp__loads is filtered by dbt to the month being built.
-- Always read a filtered ref inside a CTE: dbt appends its own alias to it.

with l as (
    select * from {{ ref('stg_logistics_oltp__loads') }}
)

select
    l.load_id,
    l.load_date,
    {{ date_key('l.load_date') }}                           as load_date_key,
    coalesce(c.customer_key, '-1')                          as customer_key,
    coalesce(r.route_key, '-1')                             as route_key,
    coalesce(lp.load_profile_key, '-1')                     as load_profile_key,
    l.weight_lbs,
    l.pieces,
    l.revenue,
    l.fuel_surcharge,
    l.accessorial_charges,
    coalesce(l.revenue, 0)
        + coalesce(l.fuel_surcharge, 0)
        + coalesce(l.accessorial_charges, 0)                as total_revenue
from l

left join {{ ref('dim_customer') }} as c
    on  c.customer_id = l.customer_id
    and l.load_date >= c.valid_from
    and l.load_date <  c.valid_to

left join {{ ref('dim_route') }} as r
    on r.route_id = l.route_id

left join {{ ref('dim_load_profile') }} as lp
    on  lp.load_type    = coalesce(l.load_type, 'unknown')
    and lp.booking_type = coalesce(l.booking_type, 'unknown')
    and lp.load_status  = coalesce(l.load_status, 'unknown')
