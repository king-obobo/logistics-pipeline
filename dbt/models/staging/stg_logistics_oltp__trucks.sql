select
    truck_id,
    unit_number,
    make,
    model_year,
    vin,
    acquisition_date,
    acquisition_mileage,
    lower(trim(fuel_type)) as fuel_type,
    tank_capacity_gallons,
    lower(trim(status)) as status,
    home_terminal
from {{ source('logistics_oltp', 'trucks') }}
