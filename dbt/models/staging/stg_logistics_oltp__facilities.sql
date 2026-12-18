select
    facility_id,
    facility_name,
    lower(trim(facility_type)) as facility_type,
    city,
    state,
    latitude,
    longitude,
    dock_doors,
    operating_hours
from {{ source('logistics_oltp', 'facilities') }}
