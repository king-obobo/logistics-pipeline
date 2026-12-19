{{ config(materialized='view') }}

with
    customers as (
        select count(*)::numeric as record_count
        from {{ ref('stg_logistics_oltp__customers') }}
    ),
    drivers as (
        select count(*)::numeric as record_count
        from {{ ref('stg_logistics_oltp__drivers') }}
    ),
    trucks as (
        select count(*)::numeric as record_count
        from {{ ref('stg_logistics_oltp__trucks') }}
    ),
    trailers as (
        select count(*)::numeric as record_count
        from {{ ref('stg_logistics_oltp__trailers') }}
    ),
    facilities as (
        select count(*)::numeric as record_count
        from {{ ref('stg_logistics_oltp__facilities') }}
    ),
    routes as (
        select count(*)::numeric as record_count
        from {{ ref('stg_logistics_oltp__routes') }}
    ),
    loads as (
        select count(*)::numeric as record_count
        from {{ ref('stg_logistics_oltp__loads') }}
    ),
    trips as (
        select count(*)::numeric as record_count
        from {{ ref('stg_logistics_oltp__trips') }}
    ),
    delivery_events as (
        select
            count(*)::numeric as total_events,
            (count(*) filter (where event_type = 'delivery'))::numeric as total_deliveries,
            (count(*) filter (
                where event_type = 'delivery'
                    and actual_datetime is not null
            ))::numeric as completed_deliveries
        from {{ ref('stg_logistics_oltp__delivery_events') }}
    ),
    fuel_purchases as (
        select count(*)::numeric as record_count
        from {{ ref('stg_logistics_oltp__fuel_purchases') }}
    ),
    maintenance_records as (
        select count(*)::numeric as record_count
        from {{ ref('stg_logistics_oltp__maintenance_records') }}
    ),
    safety_incidents as (
        select count(*)::numeric as record_count
        from {{ ref('stg_logistics_oltp__safety_incidents') }}
    )

select
    'data_landscape_overview'::text as question_id,
    'What does the logistics data landscape look like?'::text as question,
    0::integer as section_order,
    'entity'::text as dimension_name,
    'customers'::text as dimension_value,
    null::date as period_start,
    record_count as metric_value,
    'records'::text as metric_unit
from customers

union all

select
    'data_landscape_overview',
    'What does the logistics data landscape look like?',
    0,
    'entity',
    'drivers',
    null::date,
    record_count,
    'records'
from drivers

union all

select
    'data_landscape_overview',
    'What does the logistics data landscape look like?',
    0,
    'entity',
    'trucks',
    null::date,
    record_count,
    'records'
from trucks

union all

select
    'data_landscape_overview',
    'What does the logistics data landscape look like?',
    0,
    'entity',
    'trailers',
    null::date,
    record_count,
    'records'
from trailers

union all

select
    'data_landscape_overview',
    'What does the logistics data landscape look like?',
    0,
    'entity',
    'facilities',
    null::date,
    record_count,
    'records'
from facilities

union all

select
    'data_landscape_overview',
    'What does the logistics data landscape look like?',
    0,
    'entity',
    'routes',
    null::date,
    record_count,
    'records'
from routes

union all

select
    'data_landscape_overview',
    'What does the logistics data landscape look like?',
    0,
    'entity',
    'loads',
    null::date,
    record_count,
    'records'
from loads

union all

select
    'data_landscape_overview',
    'What does the logistics data landscape look like?',
    0,
    'entity',
    'trips',
    null::date,
    record_count,
    'records'
from trips

union all

select
    'data_landscape_overview',
    'What does the logistics data landscape look like?',
    0,
    'entity',
    'delivery_events',
    null::date,
    total_events,
    'records'
from delivery_events

union all

select
    'data_landscape_overview',
    'What does the logistics data landscape look like?',
    0,
    'entity',
    'deliveries',
    null::date,
    total_deliveries,
    'records'
from delivery_events

union all

select
    'data_landscape_overview',
    'What does the logistics data landscape look like?',
    0,
    'entity',
    'completed_deliveries',
    null::date,
    completed_deliveries,
    'records'
from delivery_events

union all

select
    'data_landscape_overview',
    'What does the logistics data landscape look like?',
    0,
    'entity',
    'fuel_purchases',
    null::date,
    record_count,
    'records'
from fuel_purchases

union all

select
    'data_landscape_overview',
    'What does the logistics data landscape look like?',
    0,
    'entity',
    'maintenance_records',
    null::date,
    record_count,
    'records'
from maintenance_records

union all

select
    'data_landscape_overview',
    'What does the logistics data landscape look like?',
    0,
    'entity',
    'safety_incidents',
    null::date,
    record_count,
    'records'
from safety_incidents
