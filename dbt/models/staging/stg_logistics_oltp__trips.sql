{{ config(event_time='dispatch_date') }}

select
    trip_id,
    load_id,
    driver_id,
    truck_id,
    trailer_id,
    dispatch_date,
    actual_distance_miles,
    actual_duration_hours,
    fuel_gallons_used,
    average_mpg,
    idle_time_hours,
    lower(trim(trip_status)) as trip_status
from {{ source('logistics_oltp', 'trips') }}
