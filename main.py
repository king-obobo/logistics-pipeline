import argparse
import subprocess
from pathlib import Path

from src.downloader import DEFAULT_DATASET, download_df
from src.ingest import ingest
from src.logging_setup import setup_logger


PROJECT_ROOT = Path(__file__).resolve().parent
logger = setup_logger("logistics.pipeline")


def run_pipeline(
    data_dir: Path = PROJECT_ROOT / "data",
    dataset: str = DEFAULT_DATASET,
) -> None:
    logger.info("Starting data download")
    download_df(dataset=dataset, output_dir=str(data_dir))

    logger.info("Starting PostgreSQL with Docker Compose")
    subprocess.run(
        ["docker", "compose", "up", "-d", "postgres"],
        cwd=PROJECT_ROOT,
        check=True,
    )

    logger.info("Applying database migrations")
    subprocess.run(
        ["docker", "compose", "run", "--rm", "migrate"],
        cwd=PROJECT_ROOT,
        check=True,
    )

    logger.info("Ingesting CSV files into PostgreSQL")
    ingest(data_dir)
    logger.info("Pipeline completed successfully")


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Download logistics data and ingest it into PostgreSQL."
    )
    parser.add_argument("--data-dir", type=Path, default=PROJECT_ROOT / "data")
    parser.add_argument("--dataset", default=DEFAULT_DATASET)
    args = parser.parse_args()
    run_pipeline(data_dir=args.data_dir, dataset=args.dataset)


if __name__ == "__main__":
    main()
