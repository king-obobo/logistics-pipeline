select
    maintenance_id,
    truck_id,
    maintenance_date,
    lower(trim(maintenance_type)) as maintenance_type,
    odometer_reading,
    labor_hours,
    labor_cost,
    parts_cost,
    total_cost,
    facility_location,
    downtime_hours,
    service_description
from {{ source('logistics_oltp', 'maintenance_records') }}
