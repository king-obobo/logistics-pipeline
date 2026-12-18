{{ config(event_time='scheduled_datetime') }}

select
    event_id,
    load_id,
    trip_id,
    lower(trim(event_type)) as event_type,
    facility_id,
    scheduled_datetime,
    actual_datetime,
    detention_minutes,
    on_time_flag,
    location_city,
    location_state
from {{ source('logistics_oltp', 'delivery_events') }}
