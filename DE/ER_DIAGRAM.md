# Cloudburst database ER diagram

```mermaid
erDiagram
    HIMALAYAN_STATES ||..o{ HIMALAYAN_DISTRICTS : contains
    HIMALAYAN_DISTRICTS o|..o{ HIMALAYAN_MONITORING_LOCATIONS : assigns
    HIMALAYAN_STATES ||..o{ HIMALAYAN_MONITORING_LOCATIONS : hosts
    HIMALAYAN_STATES {
        varchar id PK
        varchar code UK
        varchar name
        varchar type
        varchar capital
        varchar region
        numeric min_lat
        numeric max_lat
        numeric min_lon
        numeric max_lon
        timestamptz created_at
    }
    HIMALAYAN_DISTRICTS {
        varchar id PK
        varchar state_id FK
        varchar name
        varchar headquarters
        integer elevation_min_m
        integer elevation_max_m
        varchar primary_river_basin
        integer vulnerability_score
        timestamptz created_at
    }
    HIMALAYAN_MONITORING_LOCATIONS {
        varchar id PK
        varchar district_id FK "Optional"
        varchar state_id FK "Required"
        varchar name
        numeric latitude
        numeric longitude
        integer elevation_m
        varchar basin
        varchar sub_basin
        varchar hazard_profile
        varchar cloudburst_risk_tier
        varchar critical_power_asset
        varchar monitoring_agency
        varchar station_type
        boolean is_telemetry_active
        timestamptz created_at
    }
    EARLY_WARNING_ALERTS {
        varchar id PK
        varchar location_id "Optional source identifier"
        varchar location_name
        varchar district
        varchar state
        numeric latitude
        numeric longitude
        integer elevation_m
        varchar basin
        varchar power_asset
        varchar severity
        varchar alert_code
        varchar title
        text description
        jsonb triggers
        jsonb metrics_snapshot
        jsonb recommended_actions
        varchar status
        timestamptz triggered_at
        timestamptz valid_until
        timestamptz cooldown_until
        integer suppression_count
        timestamptz acknowledged_at
        varchar acknowledged_by
        text acknowledgment_notes
        timestamptz resolved_at
        varchar resolved_by
        text resolution_reason
        timestamptz created_at
    }
```

A state-level region can have many districts and stations. Each station has a required state and can also be assigned to one district. The two foreign keys validate the parents independently, so they allow a state and district from different parts of the hierarchy.

Deleting a district clears its stations' district reference and retains their direct state reference. Deleting a state removes its districts and directly linked stations. The implemented schema uses one-to-many relationships.

`early_warning_alerts.location_id` is an optional source identifier. Some inputs come from outside the station catalogue, and alert history retains its location context if an operator removes a station. The SQL schema defines the exact types, defaults, checks and indexes. [Canonical schema](../backend/src/db/schema.sql)
