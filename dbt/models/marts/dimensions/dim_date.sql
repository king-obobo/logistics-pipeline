with spine as (
    {{ dbt_utils.date_spine(
        datepart="day",
        start_date="cast('" ~ var('date_dim_start') ~ "' as date)",
        end_date="cast('" ~ var('date_dim_end') ~ "' as date)"
    ) }}
),

calendar as (
    select
        to_char(date_day, 'YYYYMMDD')::int                      as date_key,
        date_day::date                                          as full_date,
        extract(year from date_day)::int                        as year,
        extract(quarter from date_day)::int                     as quarter,
        extract(month from date_day)::int                       as month_number,
        trim(to_char(date_day, 'Month'))                        as month_name,
        to_char(date_day, 'YYYY-MM')                            as year_month,
        date_trunc('month', date_day)::date                     as month_start_date,
        extract(week from date_day)::int                        as iso_week,
        extract(day from date_day)::int                         as day_of_month,
        extract(isodow from date_day)::int                      as day_of_week,
        trim(to_char(date_day, 'Day'))                          as day_name,
        extract(isodow from date_day) in (6, 7)                 as is_weekend
    from spine
),

unknown_member as (
    select
        -1              as date_key,
        null::date      as full_date,
        null::int       as year,
        null::int       as quarter,
        null::int       as month_number,
        'Unknown'       as month_name,
        'Unknown'       as year_month,
        null::date      as month_start_date,
        null::int       as iso_week,
        null::int       as day_of_month,
        null::int       as day_of_week,
        'Unknown'       as day_name,
        null::boolean   as is_weekend
)

select * from calendar
union all
select * from unknown_member
