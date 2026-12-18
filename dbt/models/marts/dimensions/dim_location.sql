-- Conformed city/state dimension shared by fuel purchases (and later safety incidents).

with all_locations as (
    select location_city as city, location_state as state from {{ ref('stg_logistics_oltp__fuel_purchases') }}
    union
    select location_city, location_state from {{ ref('stg_logistics_oltp__safety_incidents') }}
    union
    select location_city, location_state from {{ ref('stg_logistics_oltp__delivery_events') }}
    union
    select city, state from {{ ref('stg_logistics_oltp__facilities') }}
),

cleaned as (
    select distinct
        initcap(trim(city))     as city,
        upper(trim(state))      as state
    from all_locations
    where city is not null or state is not null
)

select
    {{ location_key('city', 'state') }} as location_key,
    city,
    state
from cleaned

union all

select '-1', 'Unknown', 'Unknown'
