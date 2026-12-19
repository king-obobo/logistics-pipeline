-- Exposes each CSV in the data folder as a view, so report queries can use plain table names.
-- Run from the folder that contains `data/`.
CREATE OR REPLACE VIEW customers          AS SELECT * FROM read_csv_auto('data/customers.csv');
CREATE OR REPLACE VIEW delivery_events    AS SELECT * FROM read_csv_auto('data/delivery_events.csv');
CREATE OR REPLACE VIEW drivers            AS SELECT * FROM read_csv_auto('data/drivers.csv');
CREATE OR REPLACE VIEW facilities         AS SELECT * FROM read_csv_auto('data/facilities.csv');
CREATE OR REPLACE VIEW fuel_purchases     AS SELECT * FROM read_csv_auto('data/fuel_purchases.csv');
CREATE OR REPLACE VIEW loads              AS SELECT * FROM read_csv_auto('data/loads.csv');
CREATE OR REPLACE VIEW maintenance_records AS SELECT * FROM read_csv_auto('data/maintenance_records.csv');
CREATE OR REPLACE VIEW routes             AS SELECT * FROM read_csv_auto('data/routes.csv');
CREATE OR REPLACE VIEW safety_incidents   AS SELECT * FROM read_csv_auto('data/safety_incidents.csv');
CREATE OR REPLACE VIEW trailers           AS SELECT * FROM read_csv_auto('data/trailers.csv');
CREATE OR REPLACE VIEW trips              AS SELECT * FROM read_csv_auto('data/trips.csv');
CREATE OR REPLACE VIEW trucks             AS SELECT * FROM read_csv_auto('data/trucks.csv');
