# Query and index tuning findings

## Benchmark

The benchmark compares the same route-revenue aggregation for 2023, joining
`fct_loads` to `dim_date` and `dim_route`.

- Candidate index: `fct_loads (load_date_key) INCLUDE (route_key, total_revenue)`
- PostgreSQL schema: `dbt_dev_marts`
- Fact rows scanned by the baseline: 56,821
- Date-dimension rows selected for 2023: 365

## Measured plans

| Metric | Baseline | With candidate index |
|---|---:|---:|
| Execution time | 147.011 ms | 79.757 ms |
| Planning time | 0.735 ms | 0.681 ms |
| Shared buffer hits | 1,442 | 1,409 |
| Shared buffer reads | 0 | 0 |
| Rows returned by final plan node | 696 | 696 |

The indexed run took 67.254 ms less, a 45.7% decrease relative to the
baseline. Both plans reported shared-buffer hits only, with no shared-buffer
reads; these measurements are therefore cache-resident runs.

## Plan change

The baseline used a sequential scan of all 56,821 `fct_loads` rows, followed
by hash joins. The indexed plan scanned the 365 qualifying `dim_date` rows,
then used a nested loop with an index-only scan on
`idx_bench_fct_loads_date_route_revenue` (365 loops). The index-only scan
reported zero heap fetches. The route dimension remained a sequential scan,
which is reasonable for its 59 rows.

The date join produced 28,165 actual rows in both plans, versus an estimate
of 2,704 rows—about a 10.4x underestimate. The index improved this execution
but did not correct the planner's join-row estimate.

## Interpretation and limitations

This is promising evidence that the candidate index benefits this particular
query and date range. It is not yet a definitive benchmark: there is only one
recorded execution per condition, and the normal `SELECT` result values have
not been independently compared. Both plans return 696 rows, which confirms
the row count, not that every value matches.

For a stronger result, repeat each condition several times under comparable
cache conditions and compare the median of later runs. Before collecting more
no-index runs, remove the benchmark index; then recreate it for the indexed
runs. Compare the regular `SELECT` outputs as well. Index storage and impact
on dbt incremental-build time have not been measured.

## Source files

- Baseline plan: [baseline output](../_EXPLAIN_ANALYZE_BUFFERS_SETTINGS_SUMMARY_SELECT_d_year_month_r__202612202230.txt)
- Indexed plan: [indexed output](../_EXPLAIN_ANALYZE_BUFFERS_SETTINGS_SUMMARY_SELECT_d_year_month_r__202612202233.txt)
- Baseline script: [01_loads_by_route_baseline.sql](01_loads_by_route_baseline.sql)
- Index-trial script: [02_loads_by_route_index_trial.sql](02_loads_by_route_index_trial.sql)
