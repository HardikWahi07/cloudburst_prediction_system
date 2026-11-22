\set ON_ERROR_STOP on
\pset pager off
\pset format aligned
\pset null '—'

-- The view exists only in this psql session. The application uses the same joins in its service.
CREATE TEMP VIEW de_station_catalog AS
SELECT l.*, d.name AS district_name, s.name AS state_name, s.code AS state_code
FROM himalayan_monitoring_locations l
JOIN himalayan_states s ON s.id = l.state_id
LEFT JOIN himalayan_districts d ON d.id = l.district_id;

\echo '01 | Retrieve the forecast station and its administrative context'
SELECT id, name, district_name, state_name, latitude, longitude, elevation_m
FROM de_station_catalog
WHERE id = 'ihr-loc-kedarnath';

\echo '02 | Find stations in the current map viewport'
SELECT name, district_name, elevation_m
FROM de_station_catalog
WHERE latitude BETWEEN 30.5 AND 30.8
  AND longitude BETWEEN 79.0 AND 79.6
  AND elevation_m BETWEEN 0 AND 9000
ORDER BY elevation_m DESC
LIMIT 5;

\echo '03 | Prioritize extreme-risk Uttarakhand stations above 3000 m'
SELECT name, cloudburst_risk_tier, elevation_m
FROM de_station_catalog
WHERE state_code = 'UK' AND cloudburst_risk_tier = 'Extreme' AND elevation_m > 3000
ORDER BY elevation_m DESC, name;

\echo '04 | Summarize station coverage and elevation across the region'
SELECT COUNT(*) AS stations,
       COUNT(*) FILTER (WHERE is_telemetry_active) AS active_telemetry,
       MIN(elevation_m) AS lowest_m, MAX(elevation_m) AS highest_m,
       ROUND(AVG(elevation_m)) AS mean_elevation_m
FROM himalayan_monitoring_locations;

\echo '05 | Identify districts with at least three stations'
SELECT s.code AS state_code, d.name AS district, COUNT(l.id) AS stations
FROM himalayan_districts d
JOIN himalayan_states s ON s.id = d.state_id
JOIN himalayan_monitoring_locations l ON l.district_id = d.id
GROUP BY d.id, d.name, s.code
HAVING COUNT(l.id) >= 3
ORDER BY stations DESC, state_code, district;

\echo '06 | Find Uttarakhand stations above their state average elevation'
SELECT name, elevation_m
FROM de_station_catalog
WHERE state_code = 'UK'
  AND elevation_m > (
      SELECT AVG(elevation_m) FROM de_station_catalog WHERE state_code = 'UK'
  )
ORDER BY elevation_m DESC, name
LIMIT 5;

\echo '07 | Find Uttarakhand districts without a registered station'
SELECT d.name AS uncovered_district
FROM himalayan_districts d
LEFT JOIN himalayan_monitoring_locations l ON l.district_id = d.id
WHERE d.state_id = 'ihr-state-uttarakhand' AND l.id IS NULL
ORDER BY d.name;

\echo '08 | Rank district vulnerability within each state'
WITH ranking AS (
    SELECT s.code AS state_code, d.name AS district, d.vulnerability_score,
           DENSE_RANK() OVER (PARTITION BY d.state_id ORDER BY d.vulnerability_score DESC) AS rank
    FROM himalayan_districts d
    JOIN himalayan_states s ON s.id = d.state_id
    WHERE s.code IN ('HP', 'UK')
)
SELECT state_code, district, vulnerability_score, rank
FROM ranking
WHERE rank <= 2
ORDER BY state_code, rank, district;

\echo '09 | Register a temporary upper Mandakini monitoring station'
BEGIN;
INSERT INTO himalayan_monitoring_locations
    (id, district_id, state_id, name, latitude, longitude, elevation_m, basin,
     hazard_profile, monitoring_agency, cloudburst_risk_tier)
VALUES ('ihr-loc-de-sql-demo', 'ihr-dist-rudraprayag', 'ihr-state-uttarakhand', 'Mandakini DE SQL station',
        30.7110, 79.0730, 3200, 'Mandakini Basin',
        'Orographic rainfall monitoring', 'DE field exercise', 'High')
RETURNING id, district_id, cloudburst_risk_tier, is_telemetry_active;

\echo '10 | Update the risk classification and record a telemetry outage'
UPDATE himalayan_monitoring_locations
SET cloudburst_risk_tier = 'Extreme', is_telemetry_active = false
WHERE id = 'ihr-loc-de-sql-demo'
RETURNING id, cloudburst_risk_tier, is_telemetry_active;

\echo '11 | Remove the retired temporary station from the catalogue'
DELETE FROM himalayan_monitoring_locations
WHERE id = 'ihr-loc-de-sql-demo'
RETURNING id;
ROLLBACK;

\echo '12 | Reject a district vulnerability score above 100'
BEGIN;
SAVEPOINT district_check;
\set ON_ERROR_STOP off
UPDATE himalayan_districts
SET vulnerability_score = 101
WHERE id = 'ihr-dist-chamoli';
\set rejected_state :SQLSTATE
\echo 'SQLSTATE (expected 23514):' :rejected_state
\set ON_ERROR_STOP on
ROLLBACK TO district_check;
SELECT :'rejected_state' = '23514' AS constraint_rejected \gset
\if :constraint_rejected
\else
DO $$ BEGIN RAISE EXCEPTION 'Expected a district vulnerability CHECK violation'; END $$;
\endif
SELECT name, vulnerability_score
FROM himalayan_districts
WHERE id = 'ihr-dist-chamoli';
ROLLBACK;
