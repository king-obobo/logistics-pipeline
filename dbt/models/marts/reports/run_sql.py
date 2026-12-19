"""Run a SQL report file against the CSVs in the ./data folder using DuckDB.

Usage (from the logistics-pipeline folder):
    python run_sql.py path\\to\\your_report.sql
Needs:  pip install duckdb
"""

import sys
from pathlib import Path

import duckdb

DATA_DIR = Path("data")


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit("Usage: python run_sql.py path/to/report.sql")

    report = Path(sys.argv[1])
    if not report.exists():
        sys.exit(f"Cannot find the SQL file: {report}")
    if not DATA_DIR.exists():
        sys.exit(f"Cannot find the data folder: {DATA_DIR.resolve()}")

    con = duckdb.connect()
    # Make every CSV in data/ available as a table named after the file, e.g. loads.csv -> loads
    for csv_file in sorted(DATA_DIR.glob("*.csv")):
        con.execute(
            f"CREATE VIEW {csv_file.stem} AS SELECT * FROM read_csv_auto('{csv_file.as_posix()}')"
        )

    print(con.sql(report.read_text()).df().to_string(index=False))


if __name__ == "__main__":
    main()
