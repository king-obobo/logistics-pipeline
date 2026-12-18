{{
    config(
        incremental_strategy='microbatch',
        unique_key='event_id',
        event_time='scheduled_datetime',
        batch_size='month',
        lookback=2,
        begin=var('fact_begin'),
        on_schema_change='append_new_columns'
    )
}}

-- Grain: one row per pickup/delivery stop event.
-- Batched on scheduled_datetime: it is known when the event is created, whereas
-- actual_datetime is NULL until the stop happens (a NULL event_time would be skipped).
-- The lookback re-processes recent months so late actuals and detention are picked up.
-- Trips and loads are read with .render(): they must not be filtered to this batch.

with events as (
    select * from {{ ref('stg_logistics_oltp__delivery_events') }}
),

trips as (
    select trip_id, load_id, driver_id, truck_id
    from {{ ref('stg_logistics_oltp__trips').render() }}
),

loads as (
    select load_id, customer_id
    from {{ ref('stg_logistics_oltp__loads').render() }}
),

enriched as (
    select
        e.*,
        t.driver_id,
        t.truck_id,
        l.customer_id,
        -- timestamp used to pick the dimension version in force at the stop
        coalesce(e.actual_datetime, e.scheduled_datetime)   as event_ts
    from events as e
    left join trips as t
        on t.trip_id = e.trip_id
    left join loads as l
        on l.load_id = coalesce(e.load_id, t.load_id)
)

select
    e.event_id,
    e.load_id                             as load_id,
    e.trip_id,
    e.event_type,
    e.scheduled_datetime,
    e.actual_datetime,
    {{ date_key('e.scheduled_datetime') }}                  as scheduled_date_key,
    {{ date_key('e.actual_datetime') }}                     as actual_date_key,
    coalesce(f.facility_key, '-1')                          as facility_key,
    coalesce(d.driver_key, '-1')                            as driver_key,
    coalesce(tr.truck_key, '-1')                            as truck_key,
    coalesce(c.customer_key, '-1')                          as customer_key,
    e.detention_minutes,
    case
        when e.on_time_flag is true  then 1
        when e.on_time_flag is false then 0
    end                                                     as on_time_count,
    round(extract(epoch from (e.actual_datetime - e.scheduled_datetime)) / 60)::int
                                                            as minutes_late
from enriched as e

left join {{ ref('dim_facility') }} as f
    on f.facility_id = e.facility_id

left join {{ ref('dim_driver') }} as d
    on  d.driver_id = e.driver_id
    and e.event_ts >= d.valid_from
    and e.event_ts <  d.valid_to

left join {{ ref('dim_truck') }} as tr
    on  tr.truck_id = e.truck_id
    and e.event_ts >= tr.valid_from
    and e.event_ts <  tr.valid_to

left join {{ ref('dim_customer') }} as c
    on  c.customer_id = e.customer_id
    and e.event_ts >= c.valid_from
    and e.event_ts <  c.valid_to
