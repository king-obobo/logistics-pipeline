# Capstone Project

## Prerequisites

- Git
- Python 3.12
- [`uv`](https://docs.astral.sh/uv/getting-started/installation/) for Python dependency and environment management
- Docker Desktop, if you want to run the optional PostgreSQL database
- A Kaggle account and API credentials, only if you need to download the dataset

The required Python version is also recorded in `.python-version`.

## Set up from a fresh clone

Run these commands in PowerShell, replacing `<repository-url>` with the Git URL:

```powershell
git clone https://github.com/king-obobo/logistics-pipeline.git
cd logistics-pipeline
uv sync --locked
```

`uv sync --locked` creates a local `.venv` and installs the exact dependencies from `uv.lock`. You do not need to activate the virtual environment; use `uv run` for the commands below.

## Environment configuration

Create a local environment file for PostgreSQL and the optional Kaggle downloader:

```powershell
Copy-Item .env.example .env
```

Edit `.env` and replace the example PostgreSQL values as needed. Set `DBT_SCHEMA` to a unique schema suffix for your work (for example, `dbt_hez`) so collaborators do not overwrite each other's dbt models. The downloader requires `KAGGLE_USERNAME` and `KAGGLE_KEY` only when it needs to fetch the dataset. Keep `.env` private: it is excluded from Git. Do not commit credentials.

## Run the complete pipeline

The `data\` directory is not tracked by Git. To populate it on a fresh clone,
either provide Kaggle credentials in `.env` or place the required dataset CSVs
there yourself. With Docker Desktop running and database settings in `.env`,
start the pipeline from the repository root:

```powershell
uv run python main.py
```

`main.py` downloads the dataset configured by `KAGGLE_DATASET` (default:
`yogape/logistics-operations-database`), starts PostgreSQL with Docker Compose,
runs the SQL migrations, and ingests the CSV files from `data\`. The downloader
skips the download when data files already exist. Override the dataset or data
directory with `--dataset` and `--data-dir`:

```powershell
uv run python main.py --dataset owner/dataset --data-dir data
```

The database is available on `localhost` at the port in `POSTGRES_PORT`
(default `5433`). Stop it with `docker compose down`.

To re-run ingestion without downloading, starting PostgreSQL, or applying
migrations, use:

```powershell
uv run python -m src.ingest
```

The importer validates each row with Pydantic, quarantines invalid rows in the
`logistics_quarantine` schema with sensitive values redacted, and upserts accepted
rows by primary key. It also quarantines delivery events whose actual timestamp
precedes that trip's pickup. Re-running it updates changed CSV values and does
not rewrite unchanged rows.

## Build the dbt models

The dbt project, PostgreSQL profile, snapshots, marts, and package manifest are
in `dbt\`. The profile reads its connection details from `.env`; it contains
no credentials. First make sure the database is running and populated with the
`logistics_oltp` tables by following **Run the complete pipeline** above. Then
run these commands from the repository root in PowerShell:

```powershell
uv run --env-file .env dbt deps --project-dir dbt
uv run --env-file .env dbt debug --project-dir dbt --profiles-dir dbt
uv run --env-file .env dbt parse --project-dir dbt --profiles-dir dbt
uv run --env-file .env dbt build --project-dir dbt --profiles-dir dbt
```

`dbt deps` installs the pinned `dbt_utils` package. The explicit
`--profiles-dir dbt` makes dbt use the checked-in profile instead of looking
for one in your home directory. `dbt build` runs the staging models, snapshots,
dimensions, facts, and their data tests in dependency order. Run it again after
ingesting new source data to update the models and snapshot history.

## Business metrics for API use

Each business question has its own `rpt_...` model in
`dbt/models/marts/reports/`. The `fct_business_metrics` model in
`dbt/models/marts/fastapi_endpoint/` unions those reports into one table in the
configured dbt marts schema for FastAPI to query. The first report is a data
landscape overview with counts for customers, drivers, trucks, trailers,
facilities, routes, loads, trips, delivery events, deliveries, completed
deliveries, fuel purchases, maintenance records, and safety incidents. A
delivery is a delivery-type event; a completed delivery has an actual timestamp.

The table also contains these business-question metrics:

1. Total load revenue by month
2. Total load revenue by customer
3. Total load revenue by route
4. Load count by status
5. On-time delivery-event rate by scheduled month
6. Average late minutes by completed delivery-event type
7. Distance-weighted fuel efficiency by truck
8. Fuel spend by purchase month
9. Maintenance cost by truck
10. Safety incident count by incident type

The table uses a common long-form shape: `question_id`, `question`,
`section_order`, `dimension_name`, `dimension_value`, `period_start`,
`metric_value`, and `metric_unit`. Time-series metrics populate `period_start`;
other metrics leave it null. Results are not inherently ordered; use
`ORDER BY section_order, question_id, period_start NULLS LAST, dimension_value`
to show the overview first. Consumers should filter by `question_id` and use
`metric_unit` when formatting values. FastAPI can read the materialized table
after `dbt build` has refreshed it.

## Run the metrics API

After building the dbt models and configuring `.env`, start the API from the
repository root:

```powershell
uv run --env-file .env uvicorn src.api:app --reload
```

The API exposes `GET /metrics` and accepts an optional `question_id` query
parameter, for example `http://127.0.0.1:8000/metrics?question_id=monthly_total_revenue`.
It reads only `fct_business_metrics` from the dbt-generated `<DBT_SCHEMA>_marts`
schema; it does not query staging, source, dimension, or other fact models.

The ingestion history and quarantine data are also available through
`GET /ingestion-batches` and `GET /quarantined-rows`. Both endpoints support
`limit` (default 100, maximum 1000) and `offset` pagination. Quarantined rows
can be filtered by `batch_id`, for example:
`http://127.0.0.1:8000/quarantined-rows?batch_id=<batch-uuid>`. The response
includes the stored redacted payload, validation errors, and source row metadata;
the original unredacted input is not exposed.
