import os
import re
import subprocess
from datetime import datetime, timedelta, timezone
from pathlib import Path

from airflow.sdk import dag, task # pyright: ignore[reportMissingImports]


PROJECT_ROOT = Path("/opt/airflow/project")
DATA_DIR = PROJECT_ROOT / "data"
DBT_DIR = PROJECT_ROOT / "dbt"
MIGRATIONS_DIR = PROJECT_ROOT / "migrations"
REQUIRED_CSV_FILES = (
    "customers.csv",
    "drivers.csv",
    "trucks.csv",
    "trailers.csv",
    "facilities.csv",
    "routes.csv",
    "loads.csv",
    "trips.csv",
    "delivery_events.csv",
    "fuel_purchases.csv",
    "maintenance_records.csv",
    "safety_incidents.csv",
)


def project_command(*arguments: str, env: dict[str, str] | None = None) -> None:
    executable = PROJECT_ROOT / ".venv" / "bin" / arguments[0]
    subprocess.run(
        [str(executable), *arguments[1:]],
        cwd=PROJECT_ROOT,
        env=env,
        check=True,
    )


def postgres_environment() -> dict[str, str]:
    environment = os.environ.copy()
    environment.update(
        {
            "PGHOST": os.getenv("POSTGRES_HOST", "postgres"),
            "PGPORT": os.getenv("POSTGRES_PORT", "5432"),
            "PGUSER": os.environ["POSTGRES_USER"],
            "PGPASSWORD": os.environ["POSTGRES_PASSWORD"],
            "PGDATABASE": os.environ["POSTGRES_DB"],
        }
    )
    return environment


@dag(
    dag_id="logistics_pipeline",
    description="Download, validate, ingest, and model logistics data.",
    start_date=datetime(2025, 1, 1, tzinfo=timezone.utc),
    schedule=None,
    catchup=False,
    max_active_runs=1,
    default_args={
        "owner": "logistics",
        "retries": 1,
        "retry_delay": timedelta(minutes=2),
    },
    tags=["logistics", "ingestion", "dbt"],
)
def logistics_pipeline():
    @task(retries=8, retry_delay=timedelta(seconds=30))
    def wait_for_postgres() -> None:
        subprocess.run(
            ["psql", "-v", "ON_ERROR_STOP=1", "-c", "SELECT 1"],
            env=postgres_environment(),
            check=True,
            capture_output=True,
            text=True,
        )

    @task
    def download_dataset() -> None:
        project_command("python", "-m", "src.downloader")

    @task
    def validate_source_files() -> None:
        missing = [
            filename
            for filename in REQUIRED_CSV_FILES
            if not (DATA_DIR / filename).is_file()
        ]
        if missing:
            raise FileNotFoundError(
                f"Required CSV files are missing from {DATA_DIR}: {', '.join(missing)}"
            )

    @task
    def apply_migrations() -> None:
        environment = postgres_environment()
        migration_files = sorted(MIGRATIONS_DIR.glob("*.sql"))
        if not migration_files:
            raise FileNotFoundError(f"No SQL migrations found in {MIGRATIONS_DIR}")

        for migration in migration_files:
            subprocess.run(
                [
                    "psql",
                    "-v",
                    "ON_ERROR_STOP=1",
                    "-f",
                    str(migration),
                ],
                env=environment,
                check=True,
            )

    @task
    def ingest_csvs() -> None:
        project_command(
            "python",
            "-m",
            "src.ingest",
            "--data-dir",
            str(DATA_DIR),
        )

    @task
    def install_dbt_packages() -> None:
        project_command(
            "dbt",
            "deps",
            "--project-dir",
            str(DBT_DIR),
            "--profiles-dir",
            str(DBT_DIR),
        )

    @task
    def build_dbt_models() -> None:
        environment = os.environ.copy()
        environment["DBT_THREADS"] = "1"
        project_command(
            "dbt",
            "build",
            "--project-dir",
            str(DBT_DIR),
            "--profiles-dir",
            str(DBT_DIR),
            env=environment,
        )

    @task
    def verify_metrics_mart() -> None:
        schema = f"{os.getenv('DBT_SCHEMA', 'dbt_dev')}_marts"
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", schema):
            raise ValueError(f"Invalid DBT_SCHEMA value: {schema!r}")

        result = subprocess.run(
            [
                "psql",
                "-v",
                "ON_ERROR_STOP=1",
                "-At",
                "-c",
                f'SELECT COUNT(*) FROM "{schema}"."fct_business_metrics"',
            ],
            env=postgres_environment(),
            check=True,
            capture_output=True,
            text=True,
        )
        row_count = int(result.stdout.strip())
        if row_count == 0:
            raise RuntimeError("The business metrics mart was built but contains no rows.")

    database_ready = wait_for_postgres()
    files_downloaded = download_dataset()
    files_validated = validate_source_files()
    migrations_applied = apply_migrations()
    ingestion_complete = ingest_csvs()
    packages_installed = install_dbt_packages()
    models_built = build_dbt_models()
    mart_verified = verify_metrics_mart()

    database_ready >> migrations_applied >> ingestion_complete # type: ignore
    files_downloaded >> files_validated >> ingestion_complete # type: ignore
    ingestion_complete >> packages_installed >> models_built >> mart_verified # type: ignore


logistics_pipeline()
