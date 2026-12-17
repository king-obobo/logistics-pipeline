select
    customer_id,
    customer_name,
    lower(trim(customer_type)) as customer_type,
    credit_terms_days,
    lower(trim(primary_freight_type)) as primary_freight_type,
    lower(trim(account_status)) as account_status,
    contract_start_date,
    annual_revenue_potential
from {{ source('logistics_oltp', 'customers') }}
