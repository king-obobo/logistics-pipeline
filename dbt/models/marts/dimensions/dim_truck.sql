-- SCD Type 2. One row per truck version.

with versions as (
    select
        dbt_scd_id                                  as truck_key,
        truck_id,
        unit_number,
        make,
        model_year,
        vin,
        acquisition_date,
        fuel_type,
        tank_capacity_gallons,
        status,
        home_terminal,
        case
            when row_number() over (partition by truck_id order by dbt_valid_from) = 1
                then '1900-01-01'::timestamp
            else dbt_valid_from
        end                                         as valid_from,
        dbt_valid_to                                as valid_to
    from {{ ref('snap_truck') }}
),

final as (
    select
        *,
        valid_to = '9999-12-31 00:00:00'::timestamp as is_current
    from versions
),

unknown_member as (
    select
        '-1'                          as truck_key,
        '-1'                          as truck_id,
        'Unknown'                     as unit_number,
        null::varchar                 as make,
        null::smallint                as model_year,
        null::varchar                 as vin,
        null::date                    as acquisition_date,
        'unknown'                     as fuel_type,
        null::numeric                 as tank_capacity_gallons,
        'unknown'                     as status,
        'Unknown'                     as home_terminal,
        '1900-01-01'::timestamp       as valid_from,
        '9999-12-31'::timestamp       as valid_to,
        true                          as is_current
)

select * from final
union all
select * from unknown_member
