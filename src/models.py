from datetime import date, datetime
from decimal import Decimal
from typing import Annotated

from pydantic import BaseModel, ConfigDict, Field, model_validator


Identifier = Annotated[str, Field(max_length=32)]
Text16 = Annotated[str, Field(max_length=16)]
Text32 = Annotated[str, Field(max_length=32)]
Text50 = Annotated[str, Field(max_length=50)]
Text64 = Annotated[str, Field(max_length=64)]
Text80 = Annotated[str, Field(max_length=80)]
Text100 = Annotated[str, Field(max_length=100)]
Text120 = Annotated[str, Field(max_length=120)]
Text150 = Annotated[str, Field(max_length=150)]
StateCode = Annotated[str, Field(min_length=2, max_length=2, pattern=r"^[A-Z]{2}$")]
NonNegativeInt = Annotated[int, Field(ge=0, le=2_147_483_647)]
SmallInt = Annotated[int, Field(ge=-32_768, le=32_767)]

NonNegative4_1 = Annotated[Decimal, Field(max_digits=4, decimal_places=1, ge=0)]
Positive6_1 = Annotated[Decimal, Field(max_digits=6, decimal_places=1, gt=0)]
NonNegative6_2 = Annotated[Decimal, Field(max_digits=6, decimal_places=2, ge=0)]
NonNegative8_2 = Annotated[Decimal, Field(max_digits=8, decimal_places=2, ge=0)]
NonNegative8_3 = Annotated[Decimal, Field(max_digits=8, decimal_places=3, ge=0)]
NonNegative8_4 = Annotated[Decimal, Field(max_digits=8, decimal_places=4, ge=0)]
NonNegative10_2 = Annotated[Decimal, Field(max_digits=10, decimal_places=2, ge=0)]
NonNegative10_3 = Annotated[Decimal, Field(max_digits=10, decimal_places=3, ge=0)]
NonNegative10_4 = Annotated[Decimal, Field(max_digits=10, decimal_places=4, ge=0)]
NonNegative12_1 = Annotated[Decimal, Field(max_digits=12, decimal_places=1, ge=0)]
Decimal12_2 = Annotated[Decimal, Field(max_digits=12, decimal_places=2)]
NonNegative12_2 = Annotated[Decimal, Field(max_digits=12, decimal_places=2, ge=0)]
NonNegative14_2 = Annotated[Decimal, Field(max_digits=14, decimal_places=2, ge=0)]
Latitude = Annotated[Decimal, Field(max_digits=9, decimal_places=6, ge=-90, le=90)]
Longitude = Annotated[Decimal, Field(max_digits=9, decimal_places=6, ge=-180, le=180)]


class RowModel(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    @model_validator(mode="after")
    def require_naive_timestamps(self) -> "RowModel":
        for field_name in (
            "scheduled_datetime",
            "actual_datetime",
            "purchase_date",
            "incident_date",
        ):
            value = getattr(self, field_name, None)
            if isinstance(value, datetime) and value.utcoffset() is not None:
                raise ValueError(f"{field_name} must not include a timezone")
        return self


class Customer(RowModel):
    customer_id: Identifier
    customer_name: Text150
    customer_type: Text50
    credit_terms_days: NonNegativeInt
    primary_freight_type: Text80
    account_status: Text32
    contract_start_date: date
    annual_revenue_potential: NonNegative14_2


class Driver(RowModel):
    driver_id: Identifier
    first_name: Text100
    last_name: Text100
    hire_date: date
    termination_date: date | None
    license_number: Text64
    license_state: StateCode
    date_of_birth: date
    home_terminal: Text100
    employment_status: Text32
    cdl_class: Text16
    years_experience: NonNegative4_1

    @model_validator(mode="after")
    def validate_termination_date(self) -> "Driver":
        if self.employment_status == "Active" and self.termination_date is not None:
            raise ValueError("active drivers must not have a termination date")
        if self.employment_status == "Terminated" and self.termination_date is None:
            raise ValueError("terminated drivers must have a termination date")
        if (
            self.termination_date is not None
            and self.termination_date < self.hire_date
        ):
            raise ValueError("termination_date must be on or after hire_date")
        return self


class Truck(RowModel):
    truck_id: Identifier
    unit_number: Text50
    make: Text80
    model_year: SmallInt
    vin: Identifier
    acquisition_date: date
    acquisition_mileage: NonNegative12_1
    fuel_type: Text32
    tank_capacity_gallons: NonNegative8_2
    status: Text32
    home_terminal: Text100


class Trailer(RowModel):
    trailer_id: Identifier
    trailer_number: Text50
    trailer_type: Text50
    length_feet: Positive6_1
    model_year: SmallInt
    vin: Identifier
    acquisition_date: date
    status: Text32
    current_location: Text120


class Facility(RowModel):
    facility_id: Identifier
    facility_name: Text150
    facility_type: Text50
    city: Text100
    state: StateCode
    latitude: Latitude
    longitude: Longitude
    dock_doors: NonNegativeInt
    operating_hours: Text100


class Route(RowModel):
    route_id: Identifier
    origin_city: Text100
    origin_state: StateCode
    destination_city: Text100
    destination_state: StateCode
    typical_distance_miles: NonNegative10_2
    base_rate_per_mile: NonNegative10_4
    fuel_surcharge_rate: NonNegative8_4
    typical_transit_days: NonNegative6_2


class Load(RowModel):
    load_id: Identifier
    customer_id: Identifier
    route_id: Identifier
    load_date: date
    load_type: Text50
    weight_lbs: NonNegative12_2
    pieces: NonNegativeInt
    revenue: Decimal12_2
    fuel_surcharge: Decimal12_2
    accessorial_charges: Decimal12_2
    load_status: Text32
    booking_type: Text50


class Trip(RowModel):
    trip_id: Identifier
    load_id: Identifier
    driver_id: Identifier | None
    truck_id: Identifier | None
    trailer_id: Identifier | None
    dispatch_date: date
    actual_distance_miles: NonNegative10_2
    actual_duration_hours: NonNegative8_2
    fuel_gallons_used: NonNegative10_3
    average_mpg: NonNegative8_3
    idle_time_hours: NonNegative8_2
    trip_status: Text32


class DeliveryEvent(RowModel):
    event_id: Identifier
    load_id: Identifier
    trip_id: Identifier
    event_type: Text50
    facility_id: Identifier
    scheduled_datetime: datetime
    actual_datetime: datetime
    detention_minutes: NonNegativeInt
    on_time_flag: bool
    location_city: Text100
    location_state: StateCode


class FuelPurchase(RowModel):
    fuel_purchase_id: Identifier
    trip_id: Identifier
    truck_id: Identifier | None
    driver_id: Identifier | None
    purchase_date: datetime
    location_city: Text100
    location_state: StateCode
    gallons: NonNegative10_3
    price_per_gallon: NonNegative8_4
    total_cost: NonNegative12_2
    fuel_card_number: Text50


class MaintenanceRecord(RowModel):
    maintenance_id: Identifier
    truck_id: Identifier
    maintenance_date: date
    maintenance_type: Text80
    odometer_reading: NonNegative12_1
    labor_hours: NonNegative8_2
    labor_cost: NonNegative12_2
    parts_cost: NonNegative12_2
    total_cost: NonNegative12_2
    facility_location: Text120
    downtime_hours: NonNegative8_2
    service_description: str


class SafetyIncident(RowModel):
    incident_id: Identifier
    trip_id: Identifier
    truck_id: Identifier | None
    driver_id: Identifier | None
    incident_date: datetime
    incident_type: Text80
    location_city: Text100
    location_state: StateCode
    at_fault_flag: bool
    injury_flag: bool
    vehicle_damage_cost: NonNegative12_2
    cargo_damage_cost: NonNegative12_2
    claim_amount: NonNegative12_2
    preventable_flag: bool
    description: str
