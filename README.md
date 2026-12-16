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

## Download the dataset (optional)

After adding valid Kaggle credentials to `.env`, run:

```powershell
uv run python scripts/downloader.py
```

The script downloads the dataset configured by `KAGGLE_DATASET` (default: `yogape/logistics-operations-database`) into `data\`. The `data` directory is Git-ignored, so each collaborator should download it locally if they need it. If suitable data files already exist there, the downloader skips downloading again.


## Optional: start PostgreSQL

With Docker Desktop running and the database values configured in `.env`, start PostgreSQL:

```powershell
docker compose up -d postgres
docker compose ps
```

The database is available on `localhost` at the port in `POSTGRES_PORT` (default `5433`). Stop the service with:

```powershell
docker compose down
```

Apply the SQL schema files with:

```powershell
docker compose run --rm migrate
```

After the CSV files are present in `data\`, run the validated ingestion:

```powershell
uv run python -m src.ingest
```

The importer validates each row with Pydantic, quarantines invalid rows in the
`logistics_quarantine` schema with sensitive values redacted, and upserts accepted
rows by primary key. Re-running it updates changed CSV values and does not rewrite
unchanged rows.