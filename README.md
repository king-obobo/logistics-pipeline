# Capstone Project

## Prerequisites

- Git
- Python 3.12
- [`uv`](https://docs.astral.sh/uv/getting-started/installation/) for Python dependency and environment management
- Docker Desktop with Docker Compose v2 for PostgreSQL and Airflow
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

Create a local environment file for PostgreSQL, Airflow, and the optional Kaggle
downloader:

```powershell
Copy-Item .env.example .env
```

Edit `.env` and replace the example PostgreSQL and Airflow database values.
Set `DBT_SCHEMA` to a unique schema suffix for your work (for example,
`dbt_hez`) so collaborators do not overwrite each other's dbt models. The
downloader requires `KAGGLE_USERNAME` and `KAGGLE_KEY` only when it needs to
fetch the dataset. Keep `.env` private: it is excluded from Git. Do not commit
credentials.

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

## Run the pipeline with Airflow

Airflow 3.4.1 runs in Docker Desktop on Windows. The Airflow API server, DAG
processor, and scheduler are defined in `docker-compose.yml`; the custom
Airflow image is built from `Dockerfile.airflow`. Airflow has a separate
PostgreSQL metadata database and volume. It does not replace or store data in
the logistics PostgreSQL database.

The `logistics_pipeline` DAG in `airflow/dags/logistics_pipeline.py` runs these
steps:

1. Check that the logistics PostgreSQL service is ready.
2. Ask the downloader to fetch the configured Kaggle dataset if it does not
   detect existing data.
3. Check that all required CSV files exist.
4. Apply the SQL migrations.
5. Validate and ingest the CSV files, recording accepted and quarantined rows.
6. Install the pinned dbt packages and run `dbt build` (models and tests).
7. Verify that the business-metrics mart contains rows.

The DAG is **manual-triggered** (`schedule=None`). The Kaggle dataset has no
defined refresh cadence, so a daily schedule would risk repeatedly ingesting
stale local files. It is created paused; unpause it in the UI before triggering
it. Only one DAG run is allowed at a time.

On a fresh clone, either configure Kaggle credentials in `.env` or place all
12 required CSVs in `data\` before triggering the DAG. The downloader skips a
download when it finds an existing eligible file; the following validation
task checks for every required CSV and fails clearly if the folder is
incomplete. Complete the dataset in `data\` or move partial files elsewhere
before retrying.

### Configure Airflow secrets and login

The Airflow variables are listed at the bottom of `.env.example`. Copy them
into your local `.env` if you created `.env` before Airflow was added:

```powershell
Get-Content .env.example | Select-String '^AIRFLOW_'
```

Add the displayed settings to `.env`, then set:

- `AIRFLOW_DB_PASSWORD` to a local, URL-safe value (letters, digits, hyphens,
  and underscores are suitable). The password is part of Airflow's PostgreSQL
  connection URL, so avoid URL-reserved characters unless you encode them.
- `AIRFLOW_JWT_SECRET` to a new random secret. Generate one in PowerShell:

```powershell
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$bytes = New-Object byte[] 64
$rng.GetBytes($bytes)
$secret = [Convert]::ToBase64String($bytes)
$rng.Dispose()
"AIRFLOW_JWT_SECRET=$secret"
```

Copy the printed line into `.env`. Generate it once and keep it stable between
restarts. Treat it as a secret; do not commit it or paste it into chat.

`AIRFLOW_SIMPLE_AUTH_USERS` sets the UI username and role in
`username:role` form. For example, `airflow:admin` creates the local `airflow`
admin user. Airflow's SimpleAuthManager generates a password on first startup
and stores it in the `airflow_logs` Docker volume. To choose a fixed local
password, first start Airflow, then run this command. It prompts twice without
echoing or putting the password in the PowerShell command history:

```powershell
docker compose exec -it airflow-api-server python -c "import getpass,json,pathlib; p=pathlib.Path('/opt/airflow/logs/simple_auth_manager_passwords.json.generated'); users=json.loads(p.read_text()); first=getpass.getpass('New UI password: '); second=getpass.getpass('Confirm UI password: '); assert first==second, 'Passwords do not match'; users['airflow']=first; p.write_text(json.dumps(users)); print('Password updated.')"
docker compose restart airflow-api-server
```

For a different username, set `AIRFLOW_SIMPLE_AUTH_USERS` in `.env` to (for
example) `localadmin:admin`, replace the `airflow` key in that command with
`localadmin`, and recreate the Airflow services so they load the changed
configuration. This password file contains plaintext credentials; this
SimpleAuthManager setup is for local development only.

### Start and use Airflow

From the repository root in PowerShell, build and start Airflow:

```powershell
docker compose up -d --build airflow-api-server airflow-scheduler airflow-dag-processor
```

This starts the Airflow metadata database and initialization service as
dependencies. It leaves an already-running logistics PostgreSQL container
running. Wait until the Airflow services are healthy:

```powershell
docker compose ps
```

Open `http://localhost:8080` and sign in with the username from
`AIRFLOW_SIMPLE_AUTH_USERS` (default `airflow`) and the generated or fixed
password. If you have not set a fixed password, find the generated one with:

```powershell
docker compose logs --no-log-prefix airflow-api-server |
  Select-String "Password for user"
```

In the UI, unpause `logistics_pipeline`, open the DAG, and select **Trigger**.
The graph shows each step; open a task instance to view its logs and result. A
successful run ends with `verify_metrics_mart` successful. The API remains a
separate consumer of the dbt mart and is not started by this DAG.

Airflow task containers reach logistics PostgreSQL at the Compose hostname
`postgres` and container port `5432`. The host-side API continues to use
`localhost` and the published `POSTGRES_PORT` (default `5433`). The scheduler
receives the Kaggle and logistics database settings from `.env`.

### Troubleshooting Airflow credentials

The UI login password is separate from both `AIRFLOW_DB_PASSWORD` and
`AIRFLOW_JWT_SECRET`. `AIRFLOW_SIMPLE_AUTH_USERS` controls the UI username and
role; use the generated password from the API-server logs or set a fixed one
using the steps above. A UI `401` usually means the username or password does
not match the SimpleAuthManager password file.

If `airflow-init` reports `password authentication failed for user "airflow"`
after you changed `AIRFLOW_DB_PASSWORD`, the `airflow_db_data` volume was
initialized with the previous password. Changing `.env` does not change the
password inside an existing PostgreSQL data volume. Set the database role
password to the same value as `AIRFLOW_DB_PASSWORD`:

```powershell
docker compose exec -it airflow-db psql -U airflow -d airflow
```

At the `psql` prompt, enter `\password airflow`, follow its prompts, and exit
with `\q`. Then rerun initialization and start Airflow:

```powershell
docker compose run --rm airflow-init
docker compose up -d airflow-api-server airflow-scheduler airflow-dag-processor
```

This updates the Airflow metadata database only; it does not affect the
logistics database. Do not remove `airflow_db_data` or run
`docker compose down --volumes` to resolve this password mismatch.

### Stop and restart Airflow

To stop the Compose stack while preserving the database and Airflow state:

```powershell
docker compose down
```

This removes containers and networks but keeps the named PostgreSQL and
Airflow log volumes. Do **not** add `--volumes` unless you intend to delete the
logistics database, Airflow metadata, generated login password, and task logs.
To start Airflow again, use the `docker compose up` command above. If you
change files copied into `Dockerfile.airflow` (such as `src`, `dbt`, or
migrations), include `--build`; DAG files are mounted from the host and do not
require an image rebuild.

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

For the manual Airflow workflow, use `.\start-services.ps1` from PowerShell
instead. It builds and starts the Airflow API server, scheduler, DAG processor,
and their Compose dependencies, waits for their health checks, then starts
FastAPI locally. It does not trigger the DAG or run ingestion/dbt; trigger the
DAG manually in the Airflow UI after the services are ready. The Docker
services remain running if you stop FastAPI with Ctrl+C; stop them separately
with `docker compose down`.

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
