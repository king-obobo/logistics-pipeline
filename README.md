# Logistics Pipeline

A Python, PostgreSQL, Airflow, and dbt project for ingesting logistics operations data, transforming it into analytics-ready warehouse models, and serving business metrics through a FastAPI API.

## What this project does

This project turns logistics operations data into trusted, queryable business metrics. It takes 12 CSV files covering customers, loads, trips, delivery events, fleet assets, fuel, maintenance, and safety; validates and loads the data into a PostgreSQL operational schema; transforms it with dbt into a dimensional analytics warehouse; and exposes the resulting metrics through a read-only FastAPI service.

Airflow orchestrates the repeatable pipeline: check PostgreSQL, acquire and verify source files, apply database migrations, ingest the data, build the dbt models, and verify that the metrics mart contains results. Invalid records are captured in a separate quarantine schema with validation reasons and redacted sensitive values, rather than silently mixed into accepted data. The API also makes metrics and ingestion-quality history available to downstream consumers.

In industry terms, this is an **ELT data platform** with a relational **OLTP source layer**, an **OLAP dimensional warehouse**, **workflow orchestration**, data-quality controls, and an API serving layer.

## What I learned and applied

- **Data modeling:** Separate normalized operational entities from analytics-oriented facts and dimensions; define table grains and key relationships; and use a star-schema approach for reporting.
- **Reliable ingestion:** Validate untrusted CSV rows with typed schemas, check referential integrity and business rules, quarantine rejected rows with actionable reasons, redact sensitive fields, and use idempotent primary-key upserts for safe reruns.
- **Warehouse history:** Use dbt staging and marts to make transformations modular and testable, and apply **Slowly Changing Dimension (SCD) Type 2** snapshots to retain selected customer, driver, and truck attribute history.
- **Orchestration and operations:** Express task dependencies and retries as an Airflow DAG, separate Airflow metadata storage from the logistics database, and verify downstream outputs rather than treating task completion alone as success.
- **Data quality and serving:** Test model uniqueness, not-null, relationship, and historical-range expectations; publish stable, endpoint-ready metrics; and paginate/filter API responses for consumers.
- **End-to-end thinking:** Connect source acquisition, database design, ingestion, transformation, scheduling, observability through batch/quarantine records, and consumer access as one maintainable data workflow.

## Architecture and data models

The architecture diagram gives a component-level view of the pipeline. The workflow below focuses on execution order and the separate API consumer path.

![Logistics pipeline architecture](ERD/capstone_pipeline_architecture.png)

### Pipeline workflow

```mermaid
flowchart LR
    Kaggle[Kaggle dataset] --> CSV[12 logistics CSV files]
    Manual[Manual Airflow DAG trigger] --> Airflow

    subgraph Airflow[Airflow orchestration]
        DBReady[Wait for PostgreSQL]
        Download[Download dataset if needed]
        Files[Validate required CSV files]
        Migrate[Apply SQL migrations]
        Ingest[Validate rows and ingest]
        DBTDeps[Install dbt packages]
        DBTBuild[Build dbt models and tests]
        Verify[Verify business metrics mart]

        DBReady --> Migrate --> Ingest
        Download --> Files --> Ingest
        Ingest --> DBTDeps --> DBTBuild --> Verify
    end

    CSV --> Files
    Ingest --> OLTP[(PostgreSQL logistics_oltp)]
    Ingest -->|rejected rows| QuarantineDB[(PostgreSQL logistics_quarantine)]
    OLTP --> Staging[dbt staging models]
    Staging --> Warehouse[(dbt marts: facts and dimensions)]
    DBTBuild --> Warehouse
    Warehouse --> Metrics[fct_business_metrics]
    Metrics --> API[FastAPI]
    API --> Consumers[Analysts and downstream consumers]
```

The Airflow DAG is manually triggered and created paused; it does not schedule an automatic refresh. FastAPI is a separate consumer of the built metrics mart and is not started by the DAG.

### ERDs and relationships

The [OLTP ERD](ERD/capstone_OLTP_ERD.drawio.png) shows the normalized operational model. The [OLAP ERD](ERD/capstone_OLAP_ERD.drawio.png) shows the dbt dimensional warehouse. The [architecture diagram](ERD/capstone_pipeline_architecture.png) shows how the systems fit together.

#### OLTP: operational relationships

![OLTP entity relationship diagram](ERD/capstone_OLTP_ERD.drawio.png)

- A **customer** and a **route** can each be associated with many **loads**; each load references one customer and route.
- A **load** can be assigned to at most one **trip** in this model. A trip can reference a driver, truck, and trailer; those equipment/people records can each be reused across multiple trips over time.
- A **trip** can have multiple **delivery events**, **fuel purchases**, and **safety incidents**. Delivery events also reference a load and facility; fuel purchases and safety incidents reference the related truck and driver when available.
- A **truck** can have many **maintenance records**. Trucks, drivers, and facilities are master/reference entities used by operational activity.

#### OLAP: analytics relationships

![OLAP entity relationship diagram](ERD/capstone_OLAP_ERD.drawio.png)

The warehouse organizes measurable activity into fact tables and descriptive context into dimensions. Its core facts are **loads**, **trips**, **delivery events**, and **fuel purchases**. They connect to dimensions such as **date**, **customer**, **route**, **driver**, **truck**, **trailer**, **facility**, **location**, and **load profile**, so metrics can be analyzed consistently by time, customer, equipment, route, and event context.

`dim_date` is reused for different date roles—for example, load date, dispatch date, scheduled event date, actual event date, and purchase date. Customer, driver, and truck dimensions preserve selected attribute changes as SCD Type 2 history. The `fct_business_metrics` table then unions the individual report models into a common, API-friendly result shape.

## Overview

The pipeline downloads or reads CSV data, validates and loads it into PostgreSQL, builds dbt staging and mart models, and exposes business metrics and ingestion-quality records through an API.

- **Source data:** 12 CSV files describing customers, drivers, trucks, trailers, facilities, routes, loads, trips, delivery events, fuel purchases, maintenance records, and safety incidents.
- **Database:** PostgreSQL 16, with separate operational and quarantine schemas.
- **Orchestration and transformation:** Airflow 3.4.1 and dbt.
- **API:** FastAPI endpoints for business metrics, ingestion batches, and quarantined rows.

For the architectural rationale, see [decisions/architecture-decisions.md](decisions/architecture-decisions.md) and [decisions/quarantines.md](decisions/quarantines.md).

## Requirements

- Git
- Python 3.12
- [`uv`](https://docs.astral.sh/uv/getting-started/installation/) for Python dependency and environment management
- Docker Desktop with Docker Compose v2 for PostgreSQL and Airflow
- A Kaggle account and API credentials only if you need to download the dataset

The required Python version is also recorded in `.python-version`.

## How to run

### Setup

From PowerShell, clone the repository and install its locked dependencies:

```powershell
git clone https://github.com/king-obobo/logistics-pipeline.git
cd logistics-pipeline
uv sync --locked
```

`uv sync --locked` creates a local `.venv` and installs the exact dependencies from `uv.lock`. You do not need to activate the virtual environment; use `uv run` for the commands below.

### Environment variables

Create a local environment file:

```powershell
Copy-Item .env.example .env
```

Edit `.env` and replace example credentials and values. The file is excluded from Git; do not commit credentials.

| Variable | Required | Purpose |
| --- | --- | --- |
| `POSTGRES_USER` | Yes | Logistics database user. |
| `POSTGRES_PASSWORD` | Yes | Logistics database password. |
| `POSTGRES_DB` | Yes | Logistics database name. |
| `POSTGRES_PORT` | No | Host-published PostgreSQL port; defaults to `5433` in Docker Compose and dbt. |
| `POSTGRES_HOST` | No | Database host; defaults to `localhost` for host-run tools. Airflow tasks use the Compose hostname `postgres`. |
| `DBT_SCHEMA` | No | dbt schema prefix; defaults to `dbt_dev`. Set a unique value (for example, `dbt_hez`) to avoid overwriting collaborators' models. |
| `DBT_THREADS` | No | dbt thread count; defaults to `4` outside the Airflow task. |
| `KAGGLE_USERNAME`, `KAGGLE_KEY` | Only if downloading | Kaggle credentials used when the dataset is not already present in the data directory. |
| `KAGGLE_DATASET` | No | Kaggle dataset identifier; defaults to `yogape/logistics-operations-database`. |
| `AIRFLOW_DB_USER`, `AIRFLOW_DB_PASSWORD`, `AIRFLOW_DB_NAME` | For Airflow | Credentials and database name for Airflow's separate metadata database. Compose has local-development defaults; set your own values for local use. |
| `AIRFLOW_JWT_SECRET` | For Airflow | Airflow API JWT signing secret. Set a new stable secret; do not use the development fallback when sharing the environment. |
| `AIRFLOW_SIMPLE_AUTH_USERS` | For Airflow | Local Airflow UI username and role in `username:role` form; defaults to `airflow:admin`. |
| `LOG_LEVEL` | No | Logging level; defaults to `INFO`. |
| `PIPELINE_LOG_FILE` | No | Pipeline log destination; defaults to `logs/pipeline.log`. |

Airflow variables are listed at the bottom of `.env.example`. Airflow's metadata database is separate from the logistics database.

### Run the complete pipeline

The `data\` directory is not tracked by Git. To populate it on a fresh clone, either provide Kaggle credentials in `.env` or place all 12 required CSV files there yourself. With Docker Desktop running and database settings in `.env`, start the pipeline from the repository root:

```powershell
uv run python main.py
```

`main.py` downloads the dataset configured by `KAGGLE_DATASET`, starts PostgreSQL with Docker Compose, runs the SQL migrations, and ingests the CSV files from `data\`. The downloader skips the download when data files already exist. Override the dataset or data directory with `--dataset` and `--data-dir`:

```powershell
uv run python main.py --dataset owner/dataset --data-dir data
```

The database is available on `localhost` at the port in `POSTGRES_PORT` (default `5433`). Stop it with:

```powershell
docker compose down
```

To re-run ingestion without downloading, starting PostgreSQL, or applying migrations, use:

```powershell
uv run python -m src.ingest
```

The importer validates each row with Pydantic, quarantines invalid rows in the `logistics_quarantine` schema with sensitive values redacted, and upserts accepted rows by primary key. It also quarantines delivery events whose actual timestamp precedes that trip's pickup. Re-running it updates changed CSV values and does not rewrite unchanged rows.

The required CSV filenames are:

```text
customers.csv
drivers.csv
trucks.csv
trailers.csv
facilities.csv
routes.csv
loads.csv
trips.csv
delivery_events.csv
fuel_purchases.csv
maintenance_records.csv
safety_incidents.csv
```

### Run the pipeline with Airflow

Airflow 3.4.1 runs in Docker Desktop on Windows. The Airflow API server, DAG processor, and scheduler are defined in `docker-compose.yml`; the custom Airflow image is built from `Dockerfile.airflow`. Airflow has a separate PostgreSQL metadata database and volume. It does not replace or store data in the logistics PostgreSQL database.

The `logistics_pipeline` DAG in `airflow/dags/logistics_pipeline.py` checks that PostgreSQL is ready, downloads data if needed, validates that the required CSV files exist, applies migrations, ingests and quarantines rows, installs pinned dbt packages, runs `dbt build`, and verifies that the business-metrics mart contains rows.

The DAG is **manual-triggered** (`schedule=None`). The Kaggle dataset has no defined refresh cadence, so a daily schedule could repeatedly ingest stale local files. The DAG is created paused; unpause it in the UI before triggering it. Only one DAG run is allowed at a time.

On a fresh clone, either configure Kaggle credentials in `.env` or place all 12 required CSVs in `data\` before triggering the DAG. The downloader skips a download when it finds an existing eligible file; the following validation task checks for every required CSV and fails clearly if the folder is incomplete. Complete the dataset in `data\` or move partial files elsewhere before retrying.

#### Configure Airflow secrets and login

If you created `.env` before Airflow was added, copy the Airflow settings from `.env.example`:

```powershell
Get-Content .env.example | Select-String '^AIRFLOW_'
```

Set `AIRFLOW_DB_PASSWORD` to a local, URL-safe value (letters, digits, hyphens, and underscores are suitable). The password is part of Airflow's PostgreSQL connection URL, so avoid URL-reserved characters unless you encode them.

Set `AIRFLOW_JWT_SECRET` to a new random secret. Generate one in PowerShell:

```powershell
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$bytes = New-Object byte[] 64
$rng.GetBytes($bytes)
$secret = [Convert]::ToBase64String($bytes)
$rng.Dispose()
"AIRFLOW_JWT_SECRET=$secret"
```

Copy the printed line into `.env`. Generate it once and keep it stable between restarts. Treat it as a secret; do not commit it or paste it into chat.

`AIRFLOW_SIMPLE_AUTH_USERS` sets the UI username and role in `username:role` form. For example, `airflow:admin` creates the local `airflow` admin user. Airflow's SimpleAuthManager generates a password on first startup and stores it in the `airflow_logs` Docker volume. To choose a fixed local password, first start Airflow, then run this command. It prompts twice without echoing or putting the password in the PowerShell command history:

```powershell
docker compose exec -it airflow-api-server python -c "import getpass,json,pathlib; p=pathlib.Path('/opt/airflow/logs/simple_auth_manager_passwords.json.generated'); users=json.loads(p.read_text()); first=getpass.getpass('New UI password: '); second=getpass.getpass('Confirm UI password: '); assert first==second, 'Passwords do not match'; users['airflow']=first; p.write_text(json.dumps(users)); print('Password updated.')"
docker compose restart airflow-api-server
```

For a different username, set `AIRFLOW_SIMPLE_AUTH_USERS` in `.env` to (for example) `localadmin:admin`, replace the `airflow` key in that command with `localadmin`, and recreate the services so they load the changed configuration. The password file contains plaintext credentials; this SimpleAuthManager setup is for local development only.

#### Start and use Airflow

From the repository root in PowerShell, build and start Airflow:

```powershell
docker compose up -d --build airflow-api-server airflow-scheduler airflow-dag-processor
```

This starts the Airflow metadata database and initialization service as dependencies. It leaves an already-running logistics PostgreSQL container running. Wait until the Airflow services are healthy:

```powershell
docker compose ps
```

Open `http://localhost:8080` and sign in with the username from `AIRFLOW_SIMPLE_AUTH_USERS` (default `airflow`) and the generated or fixed password. If you have not set a fixed password, find the generated one with:

```powershell
docker compose logs --no-log-prefix airflow-api-server |
  Select-String "Password for user"
```

In the UI, unpause `logistics_pipeline`, open the DAG, and select **Trigger**. A successful run ends with `verify_metrics_mart` successful. The API remains a separate consumer of the dbt mart and is not started by this DAG.

Airflow task containers reach logistics PostgreSQL at the Compose hostname `postgres` and container port `5432`. The host-side API continues to use `localhost` and the published `POSTGRES_PORT` (default `5433`). The scheduler receives the Kaggle and logistics database settings from `.env`.

### Build the dbt models

The dbt project, PostgreSQL profile, snapshots, marts, and package manifest are in `dbt\`. The profile reads its connection details from `.env`; it contains no credentials. First make sure the database is running and populated with the `logistics_oltp` tables by following **Run the complete pipeline** above. Then run these commands from the repository root in PowerShell:

```powershell
uv run --env-file .env dbt deps --project-dir dbt
uv run --env-file .env dbt debug --project-dir dbt --profiles-dir dbt
uv run --env-file .env dbt parse --project-dir dbt --profiles-dir dbt
uv run --env-file .env dbt build --project-dir dbt --profiles-dir dbt
```

`dbt deps` installs the pinned `dbt_utils` package. The explicit `--profiles-dir dbt` makes dbt use the checked-in profile instead of looking for one in your home directory. `dbt build` runs the staging models, snapshots, dimensions, facts, and their data tests in dependency order. Run it again after ingesting new source data to update the models and snapshot history.

### Business metrics and API

Each business question has its own `rpt_...` model in `dbt/models/marts/reports/`. The `fct_business_metrics` model in `dbt/models/marts/fastapi_endpoint/` unions those reports into one table in the configured dbt marts schema for FastAPI to query.

The mart includes a data-landscape overview and these business-question metrics:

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

A delivery is a delivery-type event; a completed delivery has an actual timestamp. The table uses the common long-form shape `question_id`, `question`, `section_order`, `dimension_name`, `dimension_value`, `period_start`, `metric_value`, and `metric_unit`. Time-series metrics populate `period_start`; other metrics leave it null. Results are not inherently ordered; use `ORDER BY section_order, question_id, period_start NULLS LAST, dimension_value` to show the overview first. Consumers should filter by `question_id` and use `metric_unit` when formatting values. FastAPI reads this table after `dbt build` has refreshed it.

After building the dbt models and configuring `.env`, start the API from the repository root:

```powershell
uv run --env-file .env uvicorn src.api:app --reload
```

For the manual Airflow workflow, use `.\start-services.ps1` from PowerShell instead. It builds and starts the Airflow API server, scheduler, DAG processor, and their Compose dependencies, waits for their health checks, then starts FastAPI locally. It does not trigger the DAG or run ingestion/dbt; trigger the DAG manually in the Airflow UI after the services are ready. The Docker services remain running if you stop FastAPI with Ctrl+C; stop them separately with `docker compose down`.

The API exposes `GET /metrics` with an optional `question_id` query parameter. It reads only `fct_business_metrics` from the dbt-generated `<DBT_SCHEMA>_marts` schema; it does not query staging, source, dimension, or other fact models.

Ingestion history and quarantine data are also available through `GET /ingestion-batches` and `GET /quarantined-rows`. Both endpoints support `limit` (default 100, maximum 1000) and `offset` pagination. Quarantined rows can be filtered by `batch_id`. The response includes the stored redacted payload, validation errors, and source row metadata; the original unredacted input is not exposed.

## Tests

Run the unit test suite from the repository root:

```powershell
uv run python -m unittest discover -s tests -v
```

The tests cover API query construction, ingestion validation and quarantine behavior, and pipeline orchestration. Run dbt model and data tests separately with `dbt build` as described above; they require a populated PostgreSQL database.

## Example inputs and outputs

The importer expects one CSV per source table with the exact column names defined by the project; the columns may appear in any order. For example, a `customers.csv` begins like this:

```csv
customer_id,customer_name,customer_type,credit_terms_days,primary_freight_type,account_status,contract_start_date,annual_revenue_potential
CUST0001,Northwind Freight,Commercial,30,General Freight,Active,2024-01-15,500000.00
```

This is an illustrative row; related records in other files must reference valid IDs. Invalid rows are written to quarantine with validation reasons and redacted sensitive fields.

After building the mart and starting FastAPI, request monthly revenue:

```powershell
curl.exe "http://127.0.0.1:8000/metrics?question_id=monthly_total_revenue"
```

An illustrative response (actual values depend on the input data) is:

```json
[
  {
    "question_id": "monthly_total_revenue",
    "question": "How does total load revenue trend by month?",
    "section_order": 1,
    "dimension_name": "month",
    "dimension_value": "2025-01",
    "period_start": "2025-01-01",
    "metric_value": "125000.00",
    "metric_unit": "currency"
  }
]
```

To inspect recent ingestion batches:

```powershell
curl.exe "http://127.0.0.1:8000/ingestion-batches?limit=10&offset=0"
```

## Known limitations

- Source CSV data is not tracked in Git. A fresh setup needs Kaggle credentials or all required CSV files supplied locally.
- The downloader skips a fresh download if it finds an eligible file in `data\`; a partial dataset can therefore prevent download and then fail the required-file check.
- The Airflow DAG is manual-triggered and created paused; it does not provide an automatic refresh schedule.
- Ingestion upserts accepted source rows but does not delete database rows merely because they are absent from a later CSV.
- The API is read-only and has no authentication configured. Keep it on a trusted local environment unless access control is added before exposing it.
- Airflow SimpleAuthManager stores its local UI password in a plaintext file. This setup is intended for local development.
- The test suite is primarily unit-level. End-to-end operation depends on Docker services, database setup, dbt models, and valid source data.

## Troubleshooting

### Missing dataset files or Kaggle credentials

The downloader requires `KAGGLE_USERNAME` and `KAGGLE_KEY` only when it needs to fetch data. If a file already exists in `data\`, it may skip the download; check that all 12 required CSVs are present. Complete the dataset in `data\` or move partial files elsewhere before retrying.

### PostgreSQL connection failures

Check that Docker Desktop is running and inspect service health:

```powershell
docker compose ps
```

Host-run commands use `localhost` and the published `POSTGRES_PORT` (default `5433`). Airflow task containers use `postgres:5432`. Confirm that `.env` has matching `POSTGRES_USER`, `POSTGRES_PASSWORD`, and `POSTGRES_DB` values.

### dbt cannot find source tables or models

Run the complete pipeline first so the migrations and source data are present. Then run `dbt deps` and `dbt build` with `--profiles-dir dbt`. Set `DBT_SCHEMA` to a unique suffix if another collaborator is using the default schema.

### Airflow UI login returns 401

The UI password is separate from `AIRFLOW_DB_PASSWORD` and `AIRFLOW_JWT_SECRET`. `AIRFLOW_SIMPLE_AUTH_USERS` controls the UI username and role; use the generated password from the API-server logs or set a fixed one using the steps in **Configure Airflow secrets and login**.

### Airflow database password authentication fails

If `airflow-init` reports `password authentication failed for user "airflow"` after you changed `AIRFLOW_DB_PASSWORD`, the `airflow_db_data` volume was initialized with the previous password. Changing `.env` does not change the password inside an existing PostgreSQL data volume. Set the database role password to the same value as `AIRFLOW_DB_PASSWORD`:

```powershell
docker compose exec -it airflow-db psql -U airflow -d airflow
```

At the `psql` prompt, enter `\password airflow`, follow its prompts, and exit with `\q`. Then rerun initialization and start Airflow:

```powershell
docker compose run --rm airflow-init
docker compose up -d airflow-api-server airflow-scheduler airflow-dag-processor
```

This updates the Airflow metadata database only; it does not affect the logistics database. Do not remove `airflow_db_data` or run `docker compose down --volumes` to resolve this password mismatch.

### Stop and restart Airflow

To stop the Compose stack while preserving the database and Airflow state:

```powershell
docker compose down
```

This removes containers and networks but keeps the named PostgreSQL and Airflow log volumes. Do **not** add `--volumes` unless you intend to delete the logistics database, Airflow metadata, generated login password, and task logs. To start Airflow again, use the `docker compose up` command above. If you change files copied into `Dockerfile.airflow` (such as `src`, `dbt`, or migrations), include `--build`; DAG files are mounted from the host and do not require an image rebuild.
