import argparse
import csv
import hashlib
import os
from collections.abc import Mapping
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from uuid import UUID, uuid4

import psycopg
from dotenv import load_dotenv
from pydantic import ValidationError
from psycopg import sql
from psycopg.types.json import Jsonb

from .logging_setup import setup_logger
from .models import (
    Customer,
    DeliveryEvent,
    Driver,
    Facility,
    FuelPurchase,
    Load,
    MaintenanceRecord,
    Route,
    RowModel,
    SafetyIncident,
    Trailer,
    Trip,
    Truck,
)


load_dotenv()
logger = setup_logger("logistics.ingest")
CHUNK_SIZE = 1000
REDACT_FIELDS = {
    "date_of_birth",
    "first_name",
    "fuel_card_number",
    "last_name",
    "license_number",
}


@dataclass(frozen=True)
class TableSpec:
    filename: str
    table: str
    model: type[RowModel]
    foreign_keys: tuple[tuple[str, str], ...] = ()


TABLES = (
    TableSpec("customers.csv", "customers", Customer),
    TableSpec("drivers.csv", "drivers", Driver),
    TableSpec("trucks.csv", "trucks", Truck),
    TableSpec("trailers.csv", "trailers", Trailer),
    TableSpec("facilities.csv", "facilities", Facility),
    TableSpec("routes.csv", "routes", Route),
    TableSpec(
        "loads.csv",
        "loads",
        Load,
        (("customer_id", "customers"), ("route_id", "routes")),
    ),
    TableSpec(
        "trips.csv",
        "trips",
        Trip,
        (
            ("load_id", "loads"),
            ("driver_id", "drivers"),
            ("truck_id", "trucks"),
            ("trailer_id", "trailers"),
        ),
    ),
    TableSpec(
        "delivery_events.csv",
        "delivery_events",
        DeliveryEvent,
        (
            ("load_id", "loads"),
            ("trip_id", "trips"),
            ("facility_id", "facilities"),
        ),
    ),
    TableSpec(
        "fuel_purchases.csv",
        "fuel_purchases",
        FuelPurchase,
        (
            ("trip_id", "trips"),
            ("truck_id", "trucks"),
            ("driver_id", "drivers"),
        ),
    ),
    TableSpec(
        "maintenance_records.csv",
        "maintenance_records",
        MaintenanceRecord,
        (("truck_id", "trucks"),),
    ),
    TableSpec(
        "safety_incidents.csv",
        "safety_incidents",
        SafetyIncident,
        (
            ("trip_id", "trips"),
            ("truck_id", "trucks"),
            ("driver_id", "drivers"),
        ),
    ),
)


@dataclass
class Counts:
    seen: int = 0
    accepted: int = 0
    quarantined: int = 0


def redact_payload(raw: Mapping[str | None, object]) -> dict[str, object]:
    return {
        str(key): "[REDACTED]" if str(key) in REDACT_FIELDS else value
        for key, value in raw.items()
    }


def connect() -> psycopg.Connection:
    required = ("POSTGRES_USER", "POSTGRES_PASSWORD", "POSTGRES_DB")
    missing = [key for key in required if not os.getenv(key)]
    if missing:
        raise RuntimeError(f"Missing database settings: {', '.join(missing)}")

    return psycopg.connect(
        host=os.getenv("POSTGRES_HOST", "localhost"),
        port=os.getenv("POSTGRES_PORT", "5432"),
        user=os.environ["POSTGRES_USER"],
        password=os.environ["POSTGRES_PASSWORD"],
        dbname=os.environ["POSTGRES_DB"],
    )


def file_hash(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def check_schema(cursor: psycopg.Cursor) -> None:
    required_tables = [
        *(f"logistics_oltp.{table.table}" for table in TABLES),
        "logistics_quarantine.ingestion_batches",
        "logistics_quarantine.quarantined_rows",
    ]
    for table in required_tables:
        cursor.execute("SELECT to_regclass(%s)", (table,))
        result = cursor.fetchone()
        if result is None or result[0] is None:
            raise RuntimeError(
                f"Required table {table} is missing; run `docker compose run --rm migrate` first."
            )


def existing_ids(cursor: psycopg.Cursor) -> dict[str, set[str]]:
    result: dict[str, set[str]] = {}
    for table in TABLES:
        primary_key = next(iter(table.model.model_fields))
        query = sql.SQL("SELECT {} FROM logistics_oltp.{}").format(
            sql.Identifier(primary_key),
            sql.Identifier(table.table),
        )
        cursor.execute(query)
        result[table.table] = {row[0] for row in cursor.fetchall()}
    return result


def existing_trip_loads(cursor: psycopg.Cursor) -> tuple[dict[str, str], dict[str, str]]:
    cursor.execute(
        "SELECT trip_id, load_id FROM logistics_oltp.trips WHERE load_id IS NOT NULL"
    )
    by_trip = {trip_id: load_id for trip_id, load_id in cursor.fetchall()}
    return by_trip, {load_id: trip_id for trip_id, load_id in by_trip.items()}


def upsert_statement(table: TableSpec) -> tuple[sql.Composed, list[str], str]:
    columns = list(table.model.model_fields)
    primary_key = columns[0]
    updates = [column for column in columns if column != primary_key]
    assignments = sql.SQL(", ").join(
        sql.SQL("{} = EXCLUDED.{}").format(sql.Identifier(column), sql.Identifier(column))
        for column in updates
    )
    changed = sql.SQL(" OR ").join(
        sql.SQL("target.{} IS DISTINCT FROM EXCLUDED.{}").format(
            sql.Identifier(column), sql.Identifier(column)
        )
        for column in updates
    )
    placeholders = sql.SQL(", ").join(sql.Placeholder() for _ in columns)
    statement = sql.SQL(
        "INSERT INTO logistics_oltp.{} AS target ({}) VALUES ({}) "
        "ON CONFLICT ({}) DO UPDATE SET {} WHERE {}"
    ).format(
        sql.Identifier(table.table),
        sql.SQL(", ").join(sql.Identifier(column) for column in columns),
        placeholders,
        sql.Identifier(primary_key),
        assignments,
        changed,
    )
    return statement, columns, primary_key


def quarantine(
    cursor: psycopg.Cursor,
    batch_id: UUID,
    filename: str,
    row_number: int,
    source_key: str | None,
    errors: list[dict[str, str]],
    raw: Mapping[str | None, object],
) -> None:
    payload = redact_payload(raw)
    cursor.execute(
        """
        INSERT INTO logistics_quarantine.quarantined_rows
            (batch_id, source_file, source_row_number, source_key, errors, redacted_payload)
        VALUES (%s, %s, %s, %s, %s, %s)
        """,
        (batch_id, filename, row_number, source_key, Jsonb(errors), Jsonb(payload)),
    )


def validation_errors(error: ValidationError) -> list[dict[str, str]]:
    return [
        {
            "field": ".".join(str(part) for part in item["loc"]) or "row",
            "code": item["type"],
            "message": item["msg"],
        }
        for item in error.errors()
    ]


def pickup_actual_times(path: Path) -> dict[str, datetime]:
    pickup_times: dict[str, datetime] = {}
    with path.open("r", encoding="utf-8-sig", newline="") as source:
        reader = csv.DictReader(source)
        for raw in reader:
            if None in raw or (raw.get("event_type") or "").strip().casefold() != "pickup":
                continue

            cleaned = {
                key: value.strip() if isinstance(value, str) and value.strip() else None
                for key, value in raw.items()
            }
            try:
                record = DeliveryEvent.model_validate(cleaned)
            except ValidationError:
                continue

            actual_time = record.actual_datetime
            previous_time = pickup_times.get(record.trip_id)
            if previous_time is None or actual_time < previous_time:
                pickup_times[record.trip_id] = actual_time

    return pickup_times


def import_file(
    cursor: psycopg.Cursor,
    batch_id: UUID,
    path: Path,
    table: TableSpec,
    known_ids: dict[str, set[str]],
    trip_load_by_id: dict[str, str],
    trip_load_owners: dict[str, str],
    counts: Counts,
) -> None:
    fields = list(table.model.model_fields)
    with path.open("r", encoding="utf-8-sig", newline="") as source:
        reader = csv.DictReader(source)
        header = reader.fieldnames or []
        if len(header) != len(set(header)) or set(header) != set(fields):
            missing = sorted(set(fields) - set(header))
            unexpected = sorted(set(header) - set(fields))
            raise ValueError(
                f"{path.name} has an unexpected header; missing={missing}, unexpected={unexpected}"
            )

        statement, columns, primary_key = upsert_statement(table)
        seen_keys: set[str] = set()
        pending: list[tuple] = []
        trip_pickup_times = (
            pickup_actual_times(path)
            if table.table == "delivery_events"
            else {}
        )

        def flush() -> None:
            if pending:
                cursor.executemany(statement, pending)
                pending.clear()

        for row_number, raw in enumerate(reader, start=2):
            counts.seen += 1
            if None in raw:
                quarantine(
                    cursor,
                    batch_id,
                    path.name,
                    row_number,
                    None,
                    [{"field": "row", "code": "extra_columns", "message": "Row has extra columns"}],
                    raw,
                )
                counts.quarantined += 1
                continue

            cleaned = {
                key: value.strip() if isinstance(value, str) and value.strip() else None
                for key, value in raw.items()
            }
            try:
                record = table.model.model_validate(cleaned).model_dump()
            except ValidationError as error:
                key = cleaned.get(primary_key)
                quarantine(
                    cursor,
                    batch_id,
                    path.name,
                    row_number,
                    key,
                    validation_errors(error),
                    raw,
                )
                counts.quarantined += 1
                continue

            key = record[primary_key]
            reasons: list[dict[str, str]] = []
            if key in seen_keys:
                reasons.append(
                    {"field": primary_key, "code": "duplicate_source_key", "message": "Duplicate key in input file"}
                )

            for field, parent_table in table.foreign_keys:
                foreign_key = record[field]
                if foreign_key is not None and foreign_key not in known_ids[parent_table]:
                    reasons.append(
                        {
                            "field": field,
                            "code": "unknown_foreign_key",
                            "message": f"{foreign_key} does not exist in {parent_table}",
                        }
                    )

            if (
                table.table == "delivery_events"
                and record["event_type"].strip().casefold() == "delivery"
            ):
                pickup_time = trip_pickup_times.get(record["trip_id"])
                if pickup_time is not None and record["actual_datetime"] < pickup_time:
                    reasons.append(
                        {
                            "field": "actual_datetime",
                            "code": "delivery_before_pickup",
                            "message": "Delivery actual time is earlier than the trip's pickup actual time",
                        }
                    )

            if table.table == "trips":
                load_id = record["load_id"]
                owner = trip_load_owners.get(load_id)
                if owner is not None and owner != key:
                    reasons.append(
                        {
                            "field": "load_id",
                            "code": "duplicate_load_assignment",
                            "message": f"{load_id} is already assigned to trip {owner}",
                        }
                    )

            if reasons:
                quarantine(
                    cursor,
                    batch_id,
                    path.name,
                    row_number,
                    key,
                    reasons,
                    raw,
                )
                counts.quarantined += 1
                continue

            seen_keys.add(key)
            known_ids[table.table].add(key)
            if table.table == "trips":
                old_load_id = trip_load_by_id.get(key)
                new_load_id = record["load_id"]
                if old_load_id is not None and old_load_id != new_load_id:
                    trip_load_owners.pop(old_load_id, None)
                trip_load_by_id[key] = new_load_id
                trip_load_owners[new_load_id] = key

            pending.append(tuple(record[column] for column in columns))
            counts.accepted += 1
            if len(pending) >= CHUNK_SIZE:
                flush()

        flush()


def ingest(data_dir: Path) -> None:
    paths = {table.filename: data_dir / table.filename for table in TABLES}
    missing = [path.name for path in paths.values() if not path.is_file()]
    if missing:
        raise FileNotFoundError(f"Missing required CSV files: {', '.join(missing)}")

    source_files = {name: file_hash(path) for name, path in paths.items()}
    batch_id = uuid4()
    counts = Counts()

    with connect() as connection:
        with connection.cursor() as cursor:
            check_schema(cursor)
            known_ids = existing_ids(cursor)
            trip_load_by_id, trip_load_owners = existing_trip_loads(cursor)
            cursor.execute(
                """
                INSERT INTO logistics_quarantine.ingestion_batches
                    (batch_id, source_files)
                VALUES (%s, %s)
                """,
                (batch_id, Jsonb(source_files)),
            )

            for table in TABLES:
                import_file(
                    cursor,
                    batch_id,
                    paths[table.filename],
                    table,
                    known_ids,
                    trip_load_by_id,
                    trip_load_owners,
                    counts,
                )

            cursor.execute(
                """
                UPDATE logistics_quarantine.ingestion_batches
                SET completed_at = now(),
                    rows_seen = %s,
                    rows_accepted = %s,
                    rows_quarantined = %s
                WHERE batch_id = %s
                """,
                (counts.seen, counts.accepted, counts.quarantined, batch_id),
            )

    logger.info(
        "Ingestion completed: batch=%s rows_seen=%s accepted=%s quarantined=%s",
        batch_id,
        counts.seen,
        counts.accepted,
        counts.quarantined,
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Validate and ingest logistics CSV files.")
    parser.add_argument("--data-dir", type=Path, default=Path("data"))
    args = parser.parse_args()
    ingest(args.data_dir)


if __name__ == "__main__":
    main()
