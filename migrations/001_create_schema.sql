-- ============================================================================
-- LOGISTICS OPERATIONS DATABASE - PHYSICAL LAYER (POSTGRESQL 16)
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS logistics_oltp;
SET search_path TO logistics_oltp, public;

-- ----------------------------------------------------------------------------
-- 1. MASTER / REFERENCE TABLES
-- ----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS drivers (
    driver_id          VARCHAR(32) PRIMARY KEY,
    first_name         VARCHAR(100) NOT NULL,
    last_name          VARCHAR(100) NOT NULL,
    hire_date          DATE,
    termination_date   DATE,
    license_number     VARCHAR(64),
    license_state      VARCHAR(2),
    date_of_birth      DATE,
    home_terminal      VARCHAR(100),
    employment_status  VARCHAR(32),
    cdl_class          VARCHAR(16),
    years_experience   NUMERIC(4, 1),
    CONSTRAINT chk_drivers_dates CHECK (
        termination_date IS NULL OR hire_date IS NULL OR termination_date >= hire_date
    ),
    CONSTRAINT chk_drivers_experience CHECK (
        years_experience IS NULL OR years_experience >= 0
    )
);

CREATE TABLE IF NOT EXISTS trucks (
    truck_id               VARCHAR(32) PRIMARY KEY,
    unit_number            VARCHAR(50),
    make                   VARCHAR(80),
    model_year             SMALLINT,
    vin                    VARCHAR(32),
    acquisition_date       DATE,
    acquisition_mileage    NUMERIC(12, 1),
    fuel_type              VARCHAR(32),
    tank_capacity_gallons  NUMERIC(8, 2),
    status                 VARCHAR(32),
    home_terminal          VARCHAR(100),
    CONSTRAINT chk_trucks_mileage CHECK (
        acquisition_mileage IS NULL OR acquisition_mileage >= 0
    ),
    CONSTRAINT chk_trucks_tank CHECK (
        tank_capacity_gallons IS NULL OR tank_capacity_gallons >= 0
    )
);

CREATE TABLE IF NOT EXISTS trailers (
    trailer_id        VARCHAR(32) PRIMARY KEY,
    trailer_number    VARCHAR(50),
    trailer_type      VARCHAR(50),
    length_feet       NUMERIC(6, 1),
    model_year        SMALLINT,
    vin               VARCHAR(32),
    acquisition_date  DATE,
    status            VARCHAR(32),
    current_location  VARCHAR(120),
    CONSTRAINT chk_trailers_length CHECK (
        length_feet IS NULL OR length_feet > 0
    )
);

CREATE TABLE IF NOT EXISTS customers (
    customer_id             VARCHAR(32) PRIMARY KEY,
    customer_name           VARCHAR(150) NOT NULL,
    customer_type           VARCHAR(50),
    credit_terms_days       INTEGER,
    primary_freight_type    VARCHAR(80),
    account_status          VARCHAR(32),
    contract_start_date     DATE,
    annual_revenue_potential NUMERIC(14, 2),
    CONSTRAINT chk_customers_credit_terms CHECK (
        credit_terms_days IS NULL OR credit_terms_days >= 0
    ),
    CONSTRAINT chk_customers_rev_pot CHECK (
        annual_revenue_potential IS NULL OR annual_revenue_potential >= 0
    )
);

CREATE TABLE IF NOT EXISTS facilities (
    facility_id      VARCHAR(32) PRIMARY KEY,
    facility_name    VARCHAR(150) NOT NULL,
    facility_type    VARCHAR(50),
    city             VARCHAR(100),
    state            VARCHAR(2),
    latitude         NUMERIC(9, 6),
    longitude        NUMERIC(9, 6),
    dock_doors       INTEGER,
    operating_hours  VARCHAR(100),
    CONSTRAINT chk_facilities_dock_doors CHECK (
        dock_doors IS NULL OR dock_doors >= 0
    ),
    CONSTRAINT chk_facilities_latitude CHECK (
        latitude IS NULL OR latitude BETWEEN -90 AND 90
    ),
    CONSTRAINT chk_facilities_longitude CHECK (
        longitude IS NULL OR longitude BETWEEN -180 AND 180
    )
);

CREATE TABLE IF NOT EXISTS routes (
    route_id               VARCHAR(32) PRIMARY KEY,
    origin_city            VARCHAR(100),
    origin_state           VARCHAR(2),
    destination_city       VARCHAR(100),
    destination_state      VARCHAR(2),
    typical_distance_miles NUMERIC(10, 2),
    base_rate_per_mile     NUMERIC(10, 4),
    fuel_surcharge_rate    NUMERIC(8, 4),
    typical_transit_days   NUMERIC(6, 2),
    CONSTRAINT chk_routes_distance CHECK (
        typical_distance_miles IS NULL OR typical_distance_miles >= 0
    ),
    CONSTRAINT chk_routes_transit_days CHECK (
        typical_transit_days IS NULL OR typical_transit_days >= 0
    ),
    CONSTRAINT chk_routes_rates CHECK (
        (base_rate_per_mile IS NULL OR base_rate_per_mile >= 0) AND
        (fuel_surcharge_rate IS NULL OR fuel_surcharge_rate >= 0)
    )
);

-- ----------------------------------------------------------------------------
-- 2. CORE TRANSACTIONAL & DISPATCH TABLES
-- ----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS loads (
    load_id             VARCHAR(32) PRIMARY KEY,
    customer_id         VARCHAR(32) REFERENCES customers (customer_id),
    route_id            VARCHAR(32) REFERENCES routes (route_id),
    load_date           DATE,
    load_type           VARCHAR(50),
    weight_lbs          NUMERIC(12, 2),
    pieces              INTEGER,
    revenue             NUMERIC(12, 2),
    fuel_surcharge      NUMERIC(12, 2),
    accessorial_charges NUMERIC(12, 2),
    load_status         VARCHAR(32),
    booking_type        VARCHAR(50),
    CONSTRAINT chk_loads_weight CHECK (weight_lbs IS NULL OR weight_lbs >= 0),
    CONSTRAINT chk_loads_pieces CHECK (pieces IS NULL OR pieces >= 0)
);

CREATE TABLE IF NOT EXISTS trips (
    trip_id              VARCHAR(32) PRIMARY KEY,
    load_id              VARCHAR(32) UNIQUE REFERENCES loads (load_id),
    driver_id            VARCHAR(32) REFERENCES drivers (driver_id),
    truck_id             VARCHAR(32) REFERENCES trucks (truck_id),
    trailer_id           VARCHAR(32) REFERENCES trailers (trailer_id),
    dispatch_date        DATE,
    actual_distance_miles NUMERIC(10, 2),
    actual_duration_hours NUMERIC(8, 2),
    fuel_gallons_used    NUMERIC(10, 3),
    average_mpg          NUMERIC(8, 3),
    idle_time_hours      NUMERIC(8, 2),
    trip_status          VARCHAR(32),
    CONSTRAINT chk_trips_average_mpg CHECK (
        average_mpg IS NULL OR average_mpg >= 0
    ),
    CONSTRAINT chk_trips_distance CHECK (
        actual_distance_miles IS NULL OR actual_distance_miles >= 0
    ),
    CONSTRAINT chk_trips_duration CHECK (
        actual_duration_hours IS NULL OR actual_duration_hours >= 0
    ),
    CONSTRAINT chk_trips_fuel CHECK (
        fuel_gallons_used IS NULL OR fuel_gallons_used >= 0
    ),
    CONSTRAINT chk_trips_idle CHECK (
        idle_time_hours IS NULL OR idle_time_hours >= 0
    )
);

-- ----------------------------------------------------------------------------
-- 3. OPERATIONAL EVENT & EXPENSE TABLES
-- ----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS delivery_events (
    event_id           VARCHAR(32) PRIMARY KEY,
    load_id            VARCHAR(32) REFERENCES loads (load_id),
    trip_id            VARCHAR(32) REFERENCES trips (trip_id),
    event_type         VARCHAR(50),
    facility_id        VARCHAR(32) REFERENCES facilities (facility_id),
    scheduled_datetime TIMESTAMP WITHOUT TIME ZONE,
    actual_datetime    TIMESTAMP WITHOUT TIME ZONE,
    detention_minutes  INTEGER,
    on_time_flag       BOOLEAN,
    location_city      VARCHAR(100),
    location_state     VARCHAR(2),
    CONSTRAINT chk_delivery_events_detention CHECK (
        detention_minutes IS NULL OR detention_minutes >= 0
    )
);

CREATE TABLE IF NOT EXISTS fuel_purchases (
    fuel_purchase_id VARCHAR(32) PRIMARY KEY,
    trip_id          VARCHAR(32) REFERENCES trips (trip_id),
    truck_id         VARCHAR(32) REFERENCES trucks (truck_id),
    driver_id        VARCHAR(32) REFERENCES drivers (driver_id),
    purchase_date    TIMESTAMP WITHOUT TIME ZONE,
    location_city    VARCHAR(100),
    location_state   VARCHAR(2),
    gallons          NUMERIC(10, 3),
    price_per_gallon NUMERIC(8, 4),
    total_cost       NUMERIC(12, 2),
    fuel_card_number VARCHAR(50),
    CONSTRAINT chk_fuel_gallons CHECK (gallons IS NULL OR gallons >= 0),
    CONSTRAINT chk_fuel_price CHECK (price_per_gallon IS NULL OR price_per_gallon >= 0),
    CONSTRAINT chk_fuel_total_cost CHECK (total_cost IS NULL OR total_cost >= 0)
);

CREATE TABLE IF NOT EXISTS maintenance_records (
    maintenance_id     VARCHAR(32) PRIMARY KEY,
    truck_id           VARCHAR(32) NOT NULL REFERENCES trucks (truck_id),
    maintenance_date   DATE,
    maintenance_type   VARCHAR(80),
    odometer_reading   NUMERIC(12, 1),
    labor_hours        NUMERIC(8, 2),
    labor_cost         NUMERIC(12, 2),
    parts_cost         NUMERIC(12, 2),
    total_cost         NUMERIC(12, 2),
    facility_location  VARCHAR(120),
    downtime_hours     NUMERIC(8, 2),
    service_description TEXT,
    CONSTRAINT chk_maint_odometer CHECK (odometer_reading IS NULL OR odometer_reading >= 0),
    CONSTRAINT chk_maint_labor_hrs CHECK (labor_hours IS NULL OR labor_hours >= 0),
    CONSTRAINT chk_maint_downtime CHECK (downtime_hours IS NULL OR downtime_hours >= 0),
    CONSTRAINT chk_maint_costs CHECK (
        (labor_cost IS NULL OR labor_cost >= 0) AND
        (parts_cost IS NULL OR parts_cost >= 0) AND
        (total_cost IS NULL OR total_cost >= 0)
    )
);

CREATE TABLE IF NOT EXISTS safety_incidents (
    incident_id        VARCHAR(32) PRIMARY KEY,
    trip_id            VARCHAR(32) REFERENCES trips (trip_id),
    truck_id           VARCHAR(32) REFERENCES trucks (truck_id),
    driver_id          VARCHAR(32) REFERENCES drivers (driver_id),
    incident_date      TIMESTAMP WITHOUT TIME ZONE,
    incident_type      VARCHAR(80),
    location_city      VARCHAR(100),
    location_state     VARCHAR(2),
    at_fault_flag      BOOLEAN,
    injury_flag        BOOLEAN,
    vehicle_damage_cost NUMERIC(12, 2),
    cargo_damage_cost  NUMERIC(12, 2),
    claim_amount       NUMERIC(12, 2),
    preventable_flag   BOOLEAN,
    description        TEXT,
    CONSTRAINT chk_incident_costs CHECK (
        (vehicle_damage_cost IS NULL OR vehicle_damage_cost >= 0) AND
        (cargo_damage_cost IS NULL OR cargo_damage_cost >= 0) AND
        (claim_amount IS NULL OR claim_amount >= 0)
    )
);

-- ----------------------------------------------------------------------------
-- 4. FOREIGN KEY INDEXES (POSTGRESQL DOES NOT AUTO-INDEX FKs)
-- ----------------------------------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_loads_customer_id ON loads (customer_id);
CREATE INDEX IF NOT EXISTS idx_loads_route_id ON loads (route_id);
CREATE INDEX IF NOT EXISTS idx_loads_load_date ON loads (load_date);

CREATE INDEX IF NOT EXISTS idx_trips_driver_id ON trips (driver_id);
CREATE INDEX IF NOT EXISTS idx_trips_truck_id ON trips (truck_id);
CREATE INDEX IF NOT EXISTS idx_trips_trailer_id ON trips (trailer_id);
CREATE INDEX IF NOT EXISTS idx_trips_dispatch_date ON trips (dispatch_date);

CREATE INDEX IF NOT EXISTS idx_delivery_events_load_id ON delivery_events (load_id);
CREATE INDEX IF NOT EXISTS idx_delivery_events_trip_id ON delivery_events (trip_id);
CREATE INDEX IF NOT EXISTS idx_delivery_events_facility_id ON delivery_events (facility_id);

CREATE INDEX IF NOT EXISTS idx_fuel_purchases_trip_id ON fuel_purchases (trip_id);
CREATE INDEX IF NOT EXISTS idx_fuel_purchases_truck_id ON fuel_purchases (truck_id);
CREATE INDEX IF NOT EXISTS idx_fuel_purchases_driver_id ON fuel_purchases (driver_id);
CREATE INDEX IF NOT EXISTS idx_fuel_purchases_purchase_date ON fuel_purchases (purchase_date);

CREATE INDEX IF NOT EXISTS idx_maintenance_records_truck_id ON maintenance_records (truck_id);
CREATE INDEX IF NOT EXISTS idx_maintenance_records_date ON maintenance_records (maintenance_date);

CREATE INDEX IF NOT EXISTS idx_safety_incidents_trip_id ON safety_incidents (trip_id);
CREATE INDEX IF NOT EXISTS idx_safety_incidents_truck_id ON safety_incidents (truck_id);
CREATE INDEX IF NOT EXISTS idx_safety_incidents_driver_id ON safety_incidents (driver_id);
CREATE INDEX IF NOT EXISTS idx_safety_incidents_date ON safety_incidents (incident_date);

-- ----------------------------------------------------------------------------
-- 5. OPTIONAL AGGREGATED SUMMARY TABLES (FROM SCHEMA DESCRIPTION)
-- ----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS driver_monthly_metrics (
    driver_id VARCHAR(32) NOT NULL REFERENCES drivers (driver_id),
    month     DATE NOT NULL, -- normalized to first day of month, e.g. 2026-01-01
    PRIMARY KEY (driver_id, month)
);

CREATE TABLE IF NOT EXISTS truck_utilization_metrics (
    truck_id VARCHAR(32) NOT NULL REFERENCES trucks (truck_id),
    month    DATE NOT NULL, -- normalized to first day of month, e.g. 2026-01-01
    PRIMARY KEY (truck_id, month)
);