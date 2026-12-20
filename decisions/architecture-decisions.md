# Architectural Decisions

This document records the rationale for the source schema, analytical warehouse grain, and metrics API contract.

## Schema design

The PostgreSQL source schema separates reference entities (such as customers, drivers, trucks, routes, and facilities) from operational transactions (such as loads, trips, delivery events, and fuel purchases). Primary keys provide stable row identity, foreign keys express relationships, and check constraints enforce basic domain rules at the database boundary. This structure keeps operational data coherent while preserving the relationships needed for ingestion and downstream analytics. See the [OLTP schema](../migrations/001_create_schema.sql).

Ingestion batches and rejected source rows are stored in a separate `logistics_quarantine` schema rather than mixed into operational tables. This keeps invalid input out of accepted business data while retaining structured reasons and redacted source context for review. See the [quarantine schema](../migrations/002_quarantine_schema.sql) and [quarantine decisions](./quarantines.md).

The analytical layer uses dbt dimensions and facts instead of exposing the operational schema directly. This separates reporting transformations from transactional storage and gives business queries reusable, consistent dimensions.

## Warehouse grain

The core fact tables preserve the grain of their underlying business events:

- `fct_loads`: one row per load.
- `fct_trips`: one row per trip.
- `fct_delivery_events`: one row per pickup or delivery stop event.
- `fct_fuel_purchases`: one row per fuel purchase.

Keeping measures at their originating event grain makes aggregation rules explicit and reduces accidental double counting when facts are joined. For example, revenue is recorded at load grain, while fuel cost and gallons are recorded at purchase grain. Event-level rows also retain detail for analysis across dates, customers, routes, vehicles, drivers, and facilities. The grain is documented in the [fact models](../dbt/models/marts/facts/).

The API-facing `fct_business_metrics` mart has a report-row grain: one row per question and dimension value, with `period_start` distinguishing time-series rows. A common long-form schema allows different reports to be consumed through one stable interface without forcing every metric into the same business dimensions. `metric_unit` communicates how each numeric value should be interpreted. The mart tests the composite uniqueness of its row identifiers in the [marts schema tests](../dbt/models/marts/_marts.yml).

## API contract design

The API is read-only and exposes `GET` endpoints for business metrics, ingestion batches, and quarantined rows. Each endpoint has a typed response model, making its output fields and types explicit. The `/metrics` endpoint reads only the dbt-built `fct_business_metrics` mart, and the optional `question_id` filter lets clients request one business question without coupling the API to staging or fact-model implementation details.

The ingestion endpoints provide `limit`/`offset` pagination with a bounded page size; quarantined rows can additionally be filtered by `batch_id`. This supports operational inspection while limiting the size of individual responses. Quarantine responses expose structured validation errors and redacted payloads rather than original sensitive values. The implemented routes and models are in [src/api.py](../src/api.py).
