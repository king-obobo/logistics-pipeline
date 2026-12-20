# Quarantine Decisions

Invalid source rows are excluded from the operational tables and recorded in `logistics_quarantine.quarantined_rows`. Each record retains the source filename, CSV row number, source key when available, structured validation reasons, and a redacted copy of the input. Batch-level counts and source-file hashes are recorded in `logistics_quarantine.ingestion_batches`. Sensitive fields are redacted before storage, including names, date of birth, license number, and fuel-card number. See the [quarantine schema](../migrations/002_quarantine_schema.sql) and [ingestion implementation](../src/ingest.py).

## Row quarantine rules

- **Invalid row shape or values:** Quarantine a row that fails the Pydantic model for its table, including missing/invalid required values, values outside declared bounds, disallowed extra fields, or timezone-aware timestamps where the source contract expects naive timestamps. Blank CSV values are normalized to null before validation.
- **Extra values in a row:** Quarantine rows containing extra CSV columns and record an `extra_columns` reason.
- **Driver employment dates:** Accept an active driver with a null `termination_date`. Quarantine a driver whose employment status conflicts with the presence or absence of that date, or whose termination date precedes the hire date.
- **Optional foreign keys:** Preserve null assignment IDs where the source model allows them, such as a trip's driver, truck, or trailer, and optional truck/driver IDs on fuel purchases and safety incidents.
- **Unknown references:** Quarantine a row when a non-null foreign key refers to a parent record that does not exist in the ingested parent data. This prevents invalid relationships from reaching the database.
- **Duplicate source keys:** Quarantine subsequent rows with a primary key already seen in the same input file rather than allowing duplicate source records to overwrite one another in an order-dependent way.
- **Trip/load assignment:** Quarantine a trip row if its load is already assigned to a different trip, preserving the one-trip-per-load constraint.
- **Delivery before pickup:** For delivery events, quarantine an event whose actual timestamp precedes the actual pickup timestamp for that trip, when a valid pickup timestamp is available. The comparison is independent of CSV row order.

## File-level failure

A CSV whose header has missing, unexpected, or duplicate column names fails ingestion for that file instead of quarantining each row. A malformed header prevents reliable mapping of source values to model fields, so row-level validation cannot be trusted. The Airflow workflow separately checks that all required CSV files are present.

## Accepted-row behavior

Accepted rows are upserted by their table's primary key: changed CSV values update the existing row, while unchanged values are left untouched. This supports repeatable ingestion without rewriting identical records. This is an ingestion policy, not a quarantine condition.
