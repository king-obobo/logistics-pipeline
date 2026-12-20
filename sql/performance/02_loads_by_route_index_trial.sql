-- Run only after saving the no-index plan from 01_loads_by_route_baseline.sql.
-- The default dbt schema is dbt_dev_marts; change search_path if DBT_SCHEMA
-- in your environment is set to a different value.
-- This index is for measurement; retain it only if the measured benefit
-- justifies its storage and incremental-build overhead.

SET search_path TO dbt_dev_marts;

CREATE INDEX IF NOT EXISTS idx_bench_fct_loads_date_route_revenue
    ON fct_loads (load_date_key)
    INCLUDE (route_key, total_revenue);

ANALYZE fct_loads;

EXPLAIN (ANALYZE, BUFFERS, SETTINGS, SUMMARY)
SELECT
    d.year_month,
    r.route_key,
    concat_ws(
        ' -> ',
        concat_ws(', ', r.origin_city, r.origin_state),
        concat_ws(', ', r.destination_city, r.destination_state)
    ) AS route,
    round(sum(l.total_revenue), 2) AS total_revenue
FROM fct_loads AS l
JOIN dim_date AS d
    ON d.date_key = l.load_date_key
JOIN dim_route AS r
    ON r.route_key = l.route_key
WHERE d.full_date >= DATE '2023-01-01'
  AND d.full_date <  DATE '2024-01-01'
GROUP BY
    d.year_month,
    r.route_key,
    r.origin_city,
    r.origin_state,
    r.destination_city,
    r.destination_state
ORDER BY
    d.year_month,
    total_revenue DESC;

-- Run this SELECT as well if you want to compare the actual result rows.
SELECT
    d.year_month,
    r.route_key,
    concat_ws(
        ' -> ',
        concat_ws(', ', r.origin_city, r.origin_state),
        concat_ws(', ', r.destination_city, r.destination_state)
    ) AS route,
    round(sum(l.total_revenue), 2) AS total_revenue
FROM fct_loads AS l
JOIN dim_date AS d
    ON d.date_key = l.load_date_key
JOIN dim_route AS r
    ON r.route_key = l.route_key
WHERE d.full_date >= DATE '2023-01-01'
  AND d.full_date <  DATE '2024-01-01'
GROUP BY
    d.year_month,
    r.route_key,
    r.origin_city,
    r.origin_state,
    r.destination_city,
    r.destination_state
ORDER BY
    d.year_month,
    total_revenue DESC;

-- Optional cleanup if you decide not to keep the benchmark index:
-- DROP INDEX IF EXISTS idx_bench_fct_loads_date_route_revenue;
