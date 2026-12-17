import os
from pathlib import Path
from dotenv import load_dotenv
from .logging_setup import setup_logger

load_dotenv()
logger = setup_logger("logistics.downloader")

import kaggle

DEFAULT_DATASET = os.environ.get("KAGGLE_DATASET", "yogape/logistics-operations-database")
UNWANTED_FILES = (
    "DATABASE_SCHEMA.txt",
    "driver_monthly_metrics.csv",
    "truck_utilization_metrics.csv",
)


def has_existing_data(output_path: Path) -> bool:
    """Return True if output_path already contains at least one non-zip, kept file."""
    if not output_path.exists() or not output_path.is_dir():
        return False
    return any(
        item.is_file()
        and item.suffix.lower() != ".zip"
        and item.name not in UNWANTED_FILES
        for item in output_path.iterdir()
    )


def delete_unwanted_files(output_path: Path, filenames: tuple[str, ...] = UNWANTED_FILES) -> None:
    """Delete unwanted extracted files from output_path if they exist."""
    for filename in filenames:
        target = output_path / filename
        if target.is_file():
            target.unlink()
            logger.info(f"Deleted unwanted file: {target}")


def download_df(dataset: str = DEFAULT_DATASET, output_dir: str = "data") -> None:
    output_path = Path(output_dir)

    if has_existing_data(output_path):
        # Clean up unwanted files even if skipping a fresh download
        delete_unwanted_files(output_path)
        logger.info(f"Skipping download: files already exist in '{output_path}'.")
        return

    if not os.environ.get("KAGGLE_USERNAME") or not os.environ.get("KAGGLE_KEY"):
        raise RuntimeError("Missing KAGGLE_USERNAME or KAGGLE_KEY in environment.")

    output_path.mkdir(parents=True, exist_ok=True)
    api = kaggle.KaggleApi()
    api.authenticate()
    logger.info("kaggle.com: authenticated")
    api.dataset_download_cli(dataset, unzip=True, path=str(output_path))

    # Remove downloaded zip archives after extraction
    for zip_file in output_path.glob("*.zip"):
        zip_file.unlink()

    # Remove unwanted extracted files
    delete_unwanted_files(output_path)


if __name__ == "__main__":
    download_df()