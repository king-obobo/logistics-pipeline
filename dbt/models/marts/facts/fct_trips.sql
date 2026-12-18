{{
    config(
        incremental_strategy='microbatch',
        unique_key='trip_id',
        event_time='dispatch_date',
        batch_size='month',
        lookback=2,
        begin=var('fact_begin'),
        on_schema_change='append_new_columns'
    )
}}

-- Grain: one row per trip.
-- Customer and route come from the load. A load can be dated in an earlier month
-- than the dispatch, so loads are read with .render() to opt out of batch filtering.

with trips as (
    select * from {{ ref('stg_logistics_oltp__trips') }}
),

loads as (
    select load_id, customer_id, route_id
    from {{ ref('stg_logistics_oltp__loads').render() }}
)

select
    t.trip_id,
    t.load_id,
    t.dispatch_date,
    {{ date_key('t.dispatch_date') }}                       as dispatch_date_key,
    coalesce(d.driver_key, '-1')                            as driver_key,
    coalesce(tr.truck_key, '-1')                            as truck_key,
    coalesce(tl.trailer_key, '-1')                          as trailer_key,
    coalesce(c.customer_key, '-1')                          as customer_key,
    coalesce(r.route_key, '-1')                             as route_key,
    t.trip_status,
    t.actual_distance_miles,
    t.actual_duration_hours,
    t.fuel_gallons_used,
    t.idle_time_hours
from trips as t

left join loads as l
    on l.load_id = t.load_id

left join {{ ref('dim_driver') }} as d
    on  d.driver_id = t.driver_id
    and t.dispatch_date >= d.valid_from
    and t.dispatch_date <  d.valid_to

left join {{ ref('dim_truck') }} as tr
    on  tr.truck_id = t.truck_id
    and t.dispatch_date >= tr.valid_from
    and t.dispatch_date <  tr.valid_to

left join {{ ref('dim_customer') }} as c
    on  c.customer_id = l.customer_id
    and t.dispatch_date >= c.valid_from
    and t.dispatch_date <  c.valid_to

left join {{ ref('dim_trailer') }} as tl
    on tl.trailer_id = t.trailer_id

left join {{ ref('dim_route') }} as r
    on r.route_id = l.route_id
