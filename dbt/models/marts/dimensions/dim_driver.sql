-- SCD Type 2. One row per driver version.
-- Join facts with:  fact_ts >= valid_from and fact_ts < valid_to

with versions as (
    select
        dbt_scd_id                                  as driver_key,
        driver_id,
        first_name || ' ' || last_name              as full_name,
        hire_date,
        termination_date,
        license_state,
        home_terminal,
        employment_status,
        cdl_class,
        -- The first snapshot run happens "now", so the earliest version is opened back
        -- to 1900 to make sure historical facts still find a driver version.
        case
            when row_number() over (partition by driver_id order by dbt_valid_from) = 1
                then '1900-01-01'::timestamp
            else dbt_valid_from
        end                                         as valid_from,
        dbt_valid_to                                as valid_to
    from {{ ref('snap_driver') }}
),

final as (
    select
        *,
        valid_to = '9999-12-31 00:00:00'::timestamp as is_current
    from versions
),

unknown_member as (
    select
        '-1'                          as driver_key,
        '-1'                          as driver_id,
        'Unknown'                     as full_name,
        null::date                    as hire_date,
        null::date                    as termination_date,
        null::varchar                 as license_state,
        'Unknown'                     as home_terminal,
        'unknown'                     as employment_status,
        'unknown'                     as cdl_class,
        '1900-01-01'::timestamp       as valid_from,
        '9999-12-31'::timestamp       as valid_to,
        true                          as is_current
)

select * from final
union all
select * from unknown_member
