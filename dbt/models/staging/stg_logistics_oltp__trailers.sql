select
    trailer_id,
    trailer_number,
    lower(trim(trailer_type)) as trailer_type,
    length_feet,
    model_year,
    vin,
    acquisition_date,
    lower(trim(status)) as status,
    current_location
from {{ source('logistics_oltp', 'trailers') }}
