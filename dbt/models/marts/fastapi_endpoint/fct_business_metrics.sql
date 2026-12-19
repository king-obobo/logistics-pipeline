{{ config(materialized='table') }}

select * from {{ ref('rpt_data_landscape_overview') }}
union all
select * from {{ ref('rpt_monthly_total_revenue') }}
union all
select * from {{ ref('rpt_revenue_by_customer') }}
union all
select * from {{ ref('rpt_revenue_by_route') }}
union all
select * from {{ ref('rpt_loads_by_status') }}
union all
select * from {{ ref('rpt_monthly_on_time_delivery_rate') }}
union all
select * from {{ ref('rpt_average_late_minutes_by_event_type') }}
union all
select * from {{ ref('rpt_fuel_efficiency_by_truck') }}
union all
select * from {{ ref('rpt_monthly_fuel_spend') }}
union all
select * from {{ ref('rpt_maintenance_cost_by_truck') }}
union all
select * from {{ ref('rpt_safety_incidents_by_type') }}
