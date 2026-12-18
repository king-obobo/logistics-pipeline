{{ config(event_time='load_date') }}

select
    load_id,
    customer_id,
    route_id,
    load_date,
    lower(trim(load_type)) as load_type,
    weight_lbs,
    pieces,
    revenue,
    fuel_surcharge,
    accessorial_charges,
    lower(trim(load_status)) as load_status,
    lower(trim(booking_type)) as booking_type
from {{ source('logistics_oltp', 'loads') }}
