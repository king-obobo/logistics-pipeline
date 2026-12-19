-- Q1: Which routes bring in the most revenue, and which have the highest fuel surcharges?
-- To rank by surcharge instead, change the ORDER BY to total_fuel_surcharge DESC.
SELECT
    r.route_id,
    r.origin_city || ', ' || r.origin_state           AS origin,
    r.destination_city || ', ' || r.destination_state AS destination,
    COUNT(*)                                          AS loads,
    ROUND(SUM(l.revenue), 2)                          AS total_revenue,
    ROUND(SUM(l.fuel_surcharge), 2)                   AS total_fuel_surcharge
FROM loads AS l
JOIN routes AS r ON l.route_id = r.route_id
GROUP BY 1, 2, 3
ORDER BY total_revenue DESC
LIMIT 10;
