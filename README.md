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
cd logistics_pipeline
uv sync --locked
```

`uv sync --locked` creates a local `.venv` and installs the exact dependencies from `uv.lock`. You do not need to activate the virtual environment; use `uv run` for the commands below.

## Environment configuration

If you plan to use the Kaggle downloader or PostgreSQL service, create your local environment file:

```powershell
Copy-Item .env.example .env
```

Edit `.env` and replace the example values as needed. The downloader requires `KAGGLE_USERNAME` and `KAGGLE_KEY`; the PostgreSQL service uses `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB`, and optionally `POSTGRES_PORT`. Keep `.env` private: it is excluded from Git. Do not commit credentials.

## Run the complete pipeline

With valid Kaggle credentials and database settings in `.env`, and Docker
Desktop running, start the pipeline from the repository root:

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