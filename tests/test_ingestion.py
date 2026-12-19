import csv
import tempfile
import unittest
from datetime import date, datetime, timezone
from decimal import Decimal
from pathlib import Path
from uuid import uuid4

from pydantic import ValidationError

from src.ingest import Counts, TABLES, import_file, redact_payload
from src.models import DeliveryEvent, Driver, Trip


class RecordingCursor:
    def __init__(self):
        self.executed = []
        self.executed_many = []

    def execute(self, query, params):
        self.executed.append((query, params))

    def executemany(self, query, params):
        self.executed_many.append((query, list(params)))


class IngestionModelTests(unittest.TestCase):
    def test_active_driver_may_have_no_termination_date(self):
        driver = Driver(
            driver_id="DRV00001",
            first_name="Ada",
            last_name="Lovelace",
            hire_date=date(2020, 1, 1),
            termination_date=None,
            license_number="DL123",
            license_state="CA",
            date_of_birth=date(1990, 1, 1),
            home_terminal="Denver",
            employment_status="Active",
            cdl_class="A",
            years_experience=Decimal("3"),
        )
        self.assertIsNone(driver.termination_date)

    def test_active_driver_with_termination_date_is_rejected(self):
        with self.assertRaises(ValidationError):
            Driver(
                driver_id="DRV00001",
                first_name="Ada",
                last_name="Lovelace",
                hire_date=date(2020, 1, 1),
                termination_date=date(2021, 1, 1),
                license_number="DL123",
                license_state="CA",
                date_of_birth=date(1990, 1, 1),
                home_terminal="Denver",
                employment_status="Active",
                cdl_class="A",
                years_experience=Decimal("3"),
            )

    def test_trip_assignment_ids_may_be_null(self):
        trip = Trip(
            trip_id="TRIP00000001",
            load_id="LOAD00000001",
            driver_id=None,
            truck_id=None,
            trailer_id=None,
            dispatch_date=date(2022, 1, 1),
            actual_distance_miles=Decimal("100"),
            actual_duration_hours=Decimal("5.0"),
            fuel_gallons_used=Decimal("20.0"),
            average_mpg=Decimal("5.0"),
            idle_time_hours=Decimal("1.0"),
            trip_status="Completed",
        )
        self.assertIsNone(trip.driver_id)
        self.assertIsNone(trip.truck_id)
        self.assertIsNone(trip.trailer_id)

    def test_timezone_is_rejected_for_naive_source_timestamp(self):
        with self.assertRaises(ValidationError):
            DeliveryEvent(
                event_id="EVT00000001",
                load_id="LOAD00000001",
                trip_id="TRIP00000001",
                event_type="Pickup",
                facility_id="FAC00001",
                scheduled_datetime=datetime(2022, 1, 1, tzinfo=timezone.utc),
                actual_datetime=datetime(2022, 1, 1),
                detention_minutes=0,
                on_time_flag=True,
                location_city="Denver",
                location_state="CO",
            )

    def test_quarantine_payload_redacts_sensitive_fields(self):
        payload = redact_payload(
            {
                "date_of_birth": "1990-01-01",
                "driver_id": "DRV00001",
                "fuel_card_number": "FC123456",
            }
        )
        self.assertEqual(payload["date_of_birth"], "[REDACTED]")
        self.assertEqual(payload["fuel_card_number"], "[REDACTED]")
        self.assertEqual(payload["driver_id"], "DRV00001")

    def test_delivery_before_pickup_is_quarantined_regardless_of_row_order(self):
        fields = list(DeliveryEvent.model_fields)
        rows = [
            {
                "event_id": "EVT00000002",
                "load_id": "LOAD00000001",
                "trip_id": "TRIP00000001",
                "event_type": "Delivery",
                "facility_id": "FAC00001",
                "scheduled_datetime": "2022-01-01 12:00:00",
                "actual_datetime": "2022-01-01 09:00:00",
                "detention_minutes": "0",
                "on_time_flag": "true",
                "location_city": "Denver",
                "location_state": "CO",
            },
            {
                "event_id": "EVT00000001",
                "load_id": "LOAD00000001",
                "trip_id": "TRIP00000001",
                "event_type": "Pickup",
                "facility_id": "FAC00001",
                "scheduled_datetime": "2022-01-01 10:00:00",
                "actual_datetime": "2022-01-01 10:00:00",
                "detention_minutes": "0",
                "on_time_flag": "true",
                "location_city": "Denver",
                "location_state": "CO",
            },
        ]
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "delivery_events.csv"
            with path.open("w", encoding="utf-8", newline="") as output:
                writer = csv.DictWriter(output, fieldnames=fields)
                writer.writeheader()
                writer.writerows(rows)

            cursor = RecordingCursor()
            counts = Counts()
            import_file(
                cursor,
                uuid4(),
                path,
                next(table for table in TABLES if table.table == "delivery_events"),
                {
                    "delivery_events": set(),
                    "loads": {"LOAD00000001"},
                    "trips": {"TRIP00000001"},
                    "facilities": {"FAC00001"},
                },
                {},
                {},
                counts,
            )

        self.assertEqual((counts.seen, counts.accepted, counts.quarantined), (2, 1, 1))
        self.assertEqual(cursor.executed[0][1][3], "EVT00000002")
        self.assertEqual(
            cursor.executed[0][1][4].obj[0]["code"],
            "delivery_before_pickup",
        )


if __name__ == "__main__":
    unittest.main()
