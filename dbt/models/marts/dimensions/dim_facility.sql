-- SCD Type 1 (overwrite).

select
    {{ dbt_utils.generate_surrogate_key(['facility_id']) }} as facility_key,
    facility_id,
    facility_name,
    facility_type,
    city,
    state,
    latitude,
    longitude,
    dock_doors,
    operating_hours
from {{ ref('stg_logistics_oltp__facilities') }}

union all

select '-1', '-1', 'Unknown', 'unknown', null, null, null, null, null, null
