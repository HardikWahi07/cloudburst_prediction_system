\set ON_ERROR_STOP on
\pset pager off

BEGIN;

CREATE TEMP TABLE de_state (
    id varchar(64) PRIMARY KEY,
    code varchar(10) UNIQUE NOT NULL,
    name varchar(100) NOT NULL
) ON COMMIT DROP;

CREATE TEMP TABLE de_district (
    id varchar(64) PRIMARY KEY,
    state_id varchar(64) NOT NULL REFERENCES de_state(id),
    name varchar(100) NOT NULL
) ON COMMIT DROP;

CREATE TEMP TABLE de_station (
    id varchar(64) PRIMARY KEY,
    district_id varchar(64) REFERENCES de_district(id),
    direct_state_id varchar(64) REFERENCES de_state(id),
    name varchar(150) NOT NULL,
    elevation_m integer NOT NULL,
    CHECK ((district_id IS NULL) <> (direct_state_id IS NULL))
) ON COMMIT DROP;

INSERT INTO de_state SELECT id, code, name FROM himalayan_states;
INSERT INTO de_district SELECT id, state_id, name FROM himalayan_districts;
INSERT INTO de_station
SELECT id, district_id, CASE WHEN district_id IS NULL THEN state_id END, name, elevation_m
FROM himalayan_monitoring_locations;

SELECT l.name AS station, d.name AS district, s.name AS effective_state,
       l.direct_state_id IS NULL AS state_derived_from_district
FROM de_station l
LEFT JOIN de_district d ON d.id = l.district_id
JOIN de_state s ON s.id = COALESCE(d.state_id, l.direct_state_id)
WHERE l.id IN ('ihr-loc-kedarnath', 'ihr-loc-guptkashi')
ORDER BY l.name;

ROLLBACK;
