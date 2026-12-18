-- Junk dimension: every combination of load type, booking type and load status.

with combos as (
    select distinct
        coalesce(load_type, 'unknown')      as load_type,
        coalesce(booking_type, 'unknown')   as booking_type,
        coalesce(load_status, 'unknown')    as load_status
    from {{ ref('stg_logistics_oltp__loads') }}
)

select
    {{ dbt_utils.generate_surrogate_key(['load_type', 'booking_type', 'load_status']) }} as load_profile_key,
    load_type,
    booking_type,
    load_status
from combos

union all

select '-1', 'unknown', 'unknown', 'unknown'
