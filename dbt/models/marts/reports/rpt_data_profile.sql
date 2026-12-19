-- Getting to know the data: how many customers, trucks, drivers, loads, etc.
SELECT 'customers' AS metric, COUNT(*)::VARCHAR AS value FROM customers
UNION ALL SELECT 'active_customers',  COUNT(*)::VARCHAR FROM customers WHERE account_status = 'Active'
UNION ALL SELECT 'trucks',            COUNT(*)::VARCHAR FROM trucks
UNION ALL SELECT 'active_trucks',     COUNT(*)::VARCHAR FROM trucks WHERE status = 'Active'
UNION ALL SELECT 'drivers',           COUNT(*)::VARCHAR FROM drivers
UNION ALL SELECT 'employed_drivers',  COUNT(*)::VARCHAR FROM drivers WHERE employment_status = 'Active'
UNION ALL SELECT 'trailers',          COUNT(*)::VARCHAR FROM trailers
UNION ALL SELECT 'facilities',        COUNT(*)::VARCHAR FROM facilities
UNION ALL SELECT 'routes',            COUNT(*)::VARCHAR FROM routes
UNION ALL SELECT 'loads',             COUNT(*)::VARCHAR FROM loads
UNION ALL SELECT 'trips',             COUNT(*)::VARCHAR FROM trips
UNION ALL SELECT 'delivery_events',   COUNT(*)::VARCHAR FROM delivery_events
UNION ALL SELECT 'fuel_purchases',    COUNT(*)::VARCHAR FROM fuel_purchases
UNION ALL SELECT 'first_dispatch_date', MIN(dispatch_date)::VARCHAR FROM trips
UNION ALL SELECT 'last_dispatch_date',  MAX(dispatch_date)::VARCHAR FROM trips
UNION ALL SELECT 'trips_missing_driver', COUNT(*)::VARCHAR FROM trips WHERE driver_id IS NULL
UNION ALL SELECT 'trips_missing_truck',  COUNT(*)::VARCHAR FROM trips WHERE truck_id IS NULL;
