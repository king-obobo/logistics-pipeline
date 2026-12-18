-- SCD Type 2. One row per customer version.

with versions as (
    select
        dbt_scd_id                                  as customer_key,
        customer_id,
        customer_name,
        customer_type,
        primary_freight_type,
        credit_terms_days,
        account_status,
        contract_start_date,
        case
            when row_number() over (partition by customer_id order by dbt_valid_from) = 1
                then '1900-01-01'::timestamp
            else dbt_valid_from
        end                                         as valid_from,
        dbt_valid_to                                as valid_to
    from {{ ref('snap_customer') }}
),

final as (
    select
        *,
        valid_to = '9999-12-31 00:00:00'::timestamp as is_current
    from versions
),

unknown_member as (
    select
        '-1'                          as customer_key,
        '-1'                          as customer_id,
        'Unknown'                     as customer_name,
        'unknown'                     as customer_type,
        'unknown'                     as primary_freight_type,
        null::int                     as credit_terms_days,
        'unknown'                     as account_status,
        null::date                    as contract_start_date,
        '1900-01-01'::timestamp       as valid_from,
        '9999-12-31'::timestamp       as valid_to,
        true                          as is_current
)

select * from final
union all
select * from unknown_member
