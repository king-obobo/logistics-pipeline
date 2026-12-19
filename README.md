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
rows by primary key. Re-running it updates changed CSV values and does not rewrite
unchanged rows.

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

## Run the business reports

Each business question is answered by one SQL file in
`dbt\models\marts\reports\`, named `rpt_<question>.sql`. The reports read from the
dimension and fact tables, so build the dbt models first by following **Build the
dbt models** above. Then run these commands from the repository root in PowerShell.

Preview one report's results in the terminal (replace `<report_name>` with the file
name without `.sql`):

```powershell
uv run --env-file .env dbt show --select <report_name> --project-dir dbt --profiles-dir dbt
```

Add `--limit 50` to see more rows (the default is 5).

Build every report as a table or view in your schema (the one set by `DBT_SCHEMA`
in `.env`), so you can query it from any SQL client:

```powershell
uv run --env-file .env dbt run --select path:models/marts/reports --project-dir dbt --profiles-dir dbt
```

### Add a new report

1. Create a branch, for example `git checkout -b feature/data-reports`.
2. Add `rpt_<question>.sql` to `dbt\models\marts\reports\`. Select from the models
   with `{{ ref('fct_loads') }}`, `{{ ref('dim_route') }}` and so on, not from raw
   table names.
3. Run it with `dbt show` and check the output makes sense.
4. Commit, push and open a pull request.


