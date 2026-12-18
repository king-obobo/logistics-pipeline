{{
    config(
        incremental_strategy='microbatch',
        unique_key='fuel_purchase_id',
        event_time='purchase_date',
        batch_size='month',
        lookback=1,
        begin=var('fact_begin'),
        on_schema_change='append_new_columns'
    )
}}

-- Grain: one row per fuel transaction. fuel_card_number is intentionally excluded.
-- price_per_gallon is non-additive: use sum(total_cost) / sum(gallons) for averages.
-- Always read a filtered ref inside a CTE: dbt appends its own alias to it.

with f as (
    select * from {{ ref('stg_logistics_oltp__fuel_purchases') }}
)

select
    f.fuel_purchase_id,
    f.trip_id,
    f.purchase_date,
    {{ date_key('f.purchase_date') }}                       as purchase_date_key,
    coalesce(tr.truck_key, '-1')                            as truck_key,
    coalesce(d.driver_key, '-1')                            as driver_key,
    {{ location_key('f.location_city', 'f.location_state') }} as location_key,
    f.gallons,
    f.price_per_gallon,
    f.total_cost
from f

left join {{ ref('dim_truck') }} as tr
    on  tr.truck_id = f.truck_id
    and f.purchase_date >= tr.valid_from
    and f.purchase_date <  tr.valid_to

left join {{ ref('dim_driver') }} as d
    on  d.driver_id = f.driver_id
    and f.purchase_date >= d.valid_from
    and f.purchase_date <  d.valid_to
