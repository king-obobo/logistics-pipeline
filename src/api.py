import os
from datetime import date, datetime
from decimal import Decimal
from uuid import UUID

import psycopg
from dotenv import load_dotenv
from fastapi import FastAPI, Query
from psycopg import sql
from psycopg.rows import dict_row
from pydantic import BaseModel


load_dotenv()

app = FastAPI(title="Logistics Metrics API")


class BusinessMetric(BaseModel):
    question_id: str
    question: str
    section_order: int
    dimension_name: str
    dimension_value: str
    period_start: date | None
    metric_value: Decimal
    metric_unit: str


class IngestionBatch(BaseModel):
    batch_id: UUID
    started_at: datetime
    completed_at: datetime | None
    source_files: dict[str, str]
    rows_seen: int
    rows_accepted: int
    rows_quarantined: int


class QuarantinedRow(BaseModel):
    quarantine_id: int
    batch_id: UUID
    source_file: str
    source_row_number: int
    source_key: str | None
    errors: list[dict[str, str]]
    redacted_payload: dict[str, object]
    quarantined_at: datetime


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


@app.get("/metrics", response_model=list[BusinessMetric])
def get_metrics(question_id: str | None = None) -> list[BusinessMetric]:
    schema = f"{os.getenv('DBT_SCHEMA', 'dbt_dev')}_marts"
    query = sql.SQL(
        """
        SELECT
            question_id,
            question,
            section_order,
            dimension_name,
            dimension_value,
            period_start,
            metric_value,
            metric_unit
        FROM {}.{}
        """
    ).format(sql.Identifier(schema), sql.Identifier("fct_business_metrics"))
    params: tuple[str, ...] = ()
    if question_id is not None:
        query += sql.SQL(" WHERE question_id = %s")
        params = (question_id,)
    query += sql.SQL(
        " ORDER BY section_order, question_id, period_start NULLS LAST, dimension_value"
    )

    with connect() as connection:
        with connection.cursor(row_factory=dict_row) as cursor:
            cursor.execute(query, params)
            return [BusinessMetric.model_validate(row) for row in cursor.fetchall()]


@app.get("/ingestion-batches", response_model=list[IngestionBatch])
def get_ingestion_batches(
    limit: int = Query(default=100, ge=1, le=1000),
    offset: int = Query(default=0, ge=0),
) -> list[IngestionBatch]:
    query = sql.SQL(
        """
        SELECT
            batch_id,
            started_at,
            completed_at,
            source_files,
            rows_seen,
            rows_accepted,
            rows_quarantined
        FROM logistics_quarantine.ingestion_batches
        ORDER BY started_at DESC, batch_id DESC
        LIMIT %s OFFSET %s
        """
    )

    with connect() as connection:
        with connection.cursor(row_factory=dict_row) as cursor:
            cursor.execute(query, (limit, offset))
            return [IngestionBatch.model_validate(row) for row in cursor.fetchall()]


@app.get("/quarantined-rows", response_model=list[QuarantinedRow])
def get_quarantined_rows(
    batch_id: UUID | None = None,
    limit: int = Query(default=100, ge=1, le=1000),
    offset: int = Query(default=0, ge=0),
) -> list[QuarantinedRow]:
    query = sql.SQL(
        """
        SELECT
            quarantine_id,
            batch_id,
            source_file,
            source_row_number,
            source_key,
            errors,
            redacted_payload,
            quarantined_at
        FROM logistics_quarantine.quarantined_rows
        """
    )
    params: tuple[object, ...] = ()
    if batch_id is not None:
        query += sql.SQL(" WHERE batch_id = %s")
        params = (batch_id,)
    query += sql.SQL(" ORDER BY quarantine_id DESC LIMIT %s OFFSET %s")
    params += (limit, offset)

    with connect() as connection:
        with connection.cursor(row_factory=dict_row) as cursor:
            cursor.execute(query, params)
            return [QuarantinedRow.model_validate(row) for row in cursor.fetchall()]
