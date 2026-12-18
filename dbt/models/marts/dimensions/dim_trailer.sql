-- SCD Type 1 (overwrite). Volatile current_location is intentionally excluded.

select
    {{ dbt_utils.generate_surrogate_key(['trailer_id']) }}  as trailer_key,
    trailer_id,
    trailer_number,
    trailer_type,
    length_feet,
    model_year,
    vin,
    acquisition_date,
    status
from {{ ref('stg_logistics_oltp__trailers') }}

union all

select '-1', '-1', 'Unknown', 'unknown', null, null, null, null, 'unknown'
