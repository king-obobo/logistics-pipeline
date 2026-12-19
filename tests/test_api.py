import os
import unittest
from unittest.mock import patch
from uuid import UUID

from psycopg import sql

from src.api import get_ingestion_batches, get_metrics, get_quarantined_rows


class FakeCursor:
    def __init__(self):
        self.query = None
        self.params = None

    def __enter__(self):
        return self

    def __exit__(self, _exc_type, _exc_value, _traceback):
        return False

    def execute(self, query, params):
        self.query = query
        self.params = params

    def fetchall(self):
        return []


class FakeConnection:
    def __init__(self):
        self.fake_cursor = FakeCursor()

    def __enter__(self):
        return self

    def __exit__(self, _exc_type, _exc_value, _traceback):
        return False

    def cursor(self, *, row_factory=None):
        return self.fake_cursor


class ApiTests(unittest.TestCase):
    def test_queries_only_the_api_mart_and_filters_by_question_id(self):
        connection = FakeConnection()
        env = {
            "POSTGRES_USER": "user",
            "POSTGRES_PASSWORD": "password",
            "POSTGRES_DB": "database",
            "DBT_SCHEMA": "dbt_test",
        }
        with patch.dict(os.environ, env), patch(
            "src.api.psycopg.connect", return_value=connection
        ):
            result = get_metrics(question_id="monthly_total_revenue")

        self.assertEqual(result, [])
        query = connection.fake_cursor.query
        assert query is not None
        self.assertIsInstance(query, (sql.SQL, sql.Composed))
        query = query.as_string(None)
        self.assertIn('"dbt_test_marts"."fct_business_metrics"', query)
        self.assertNotIn("staging", query)
        self.assertNotIn("logistics_oltp", query)
        self.assertEqual(connection.fake_cursor.params, ("monthly_total_revenue",))

    def test_missing_database_settings_are_reported(self):
        with patch.dict(os.environ, {}, clear=True):
            with self.assertRaisesRegex(RuntimeError, "POSTGRES_USER"):
                get_metrics()

    def test_ingestion_batches_are_paginated_and_read_from_quarantine_schema(self):
        connection = FakeConnection()
        env = {
            "POSTGRES_USER": "user",
            "POSTGRES_PASSWORD": "password",
            "POSTGRES_DB": "database",
        }
        with patch.dict(os.environ, env), patch(
            "src.api.psycopg.connect", return_value=connection
        ):
            result = get_ingestion_batches(limit=25, offset=50)

        self.assertEqual(result, [])
        query = connection.fake_cursor.query
        assert query is not None
        self.assertIsInstance(query, (sql.SQL, sql.Composed))
        query = query.as_string(None)
        self.assertIn("logistics_quarantine.ingestion_batches", query)
        self.assertIn("LIMIT %s OFFSET %s", query)
        self.assertEqual(connection.fake_cursor.params, (25, 50))

    def test_quarantined_rows_can_be_filtered_by_batch_and_are_paginated(self):
        connection = FakeConnection()
        batch_id = UUID("cd34945b-6e22-4e99-8a26-3cce54d41770")
        env = {
            "POSTGRES_USER": "user",
            "POSTGRES_PASSWORD": "password",
            "POSTGRES_DB": "database",
        }
        with patch.dict(os.environ, env), patch(
            "src.api.psycopg.connect", return_value=connection
        ):
            result = get_quarantined_rows(batch_id=batch_id, limit=10, offset=20)

        self.assertEqual(result, [])
        query = connection.fake_cursor.query
        assert query is not None
        self.assertIsInstance(query, sql.Composed)
        query = query.as_string(None)
        self.assertIn("logistics_quarantine.quarantined_rows", query)
        self.assertIn("redacted_payload", query)
        self.assertNotIn("raw_payload", query)
        self.assertIn("WHERE batch_id = %s", query)
        self.assertIn("LIMIT %s OFFSET %s", query)
        self.assertEqual(
            connection.fake_cursor.params,
            (batch_id, 10, 20),
        )


if __name__ == "__main__":
    unittest.main()
