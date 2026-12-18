select
    driver_id,
    first_name,
    last_name,
    hire_date,
    termination_date,
    license_number,
    license_state,
    date_of_birth,
    home_terminal,
    lower(trim(employment_status)) as employment_status,
    lower(trim(cdl_class)) as cdl_class,
    years_experience
from {{ source('logistics_oltp', 'drivers') }}
