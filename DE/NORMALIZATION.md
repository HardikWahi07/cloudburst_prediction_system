# Normalization of the Himalayan station catalogue

The catalogue supports a station lookup, geographic filters, and counts by district or state. Kedarnath and Guptkashi are an example of two station entries that share Rudraprayag and Uttarakhand.

| Stage | Design and transformation |
| --- | --- |
| Before 1NF | A conceptual regional record has a repeating list of districts and a repeating list of stations inside each district. Adding or filtering one station requires unpacking those lists. |
| 1NF | Expand the lists into one row per station assignment and store atomic fields such as `latitude`, `longitude`, `district_name`, and `state_name`. In a conceptual worksheet with a station number assigned locally within each district, the key is `(district_id, local_station_number)`. |
| 2NF | In the worksheet, station attributes need the full key, while district name, headquarters and vulnerability depend just on `district_id`. Move those district attributes into their own table. In the implemented schema, globally unique station IDs replace the worksheet's district-scoped numbers. The actual station key is a single column and has no partial dependencies. |
| 3NF | Store state name, code and capital in the state table. To complete the transformation, remove the redundant `state_id` from district-assigned station rows, because `station_id → district_id → state_id`. Keep a `direct_state_id` only for stations without a district. A check on these two nullable foreign keys can require exactly one parent. A join recovers the effective state. |

## Functional dependencies in the implemented catalogue

| Relation | Functional dependencies |
| --- | --- |
| `himalayan_states` | `id` determines all row attributes. `code` is also a candidate key because it is unique and required. |
| `himalayan_districts` | `id` determines `state_id`, name, headquarters, elevation bounds, basin and vulnerability score. Several districts may share a state or basin. |
| `himalayan_monitoring_locations` | `id` determines `district_id`, `state_id` and the station attributes. When a station has a district, that district also determines its expected state. |

States and districts reach 3NF under these dependencies. The implemented station table reaches 2NF and retains a 3NF exception because it stores a direct state link even for district-assigned stations. The direct link allows state lookup and preserves the station's state when a district is removed. The two foreign keys verify that both parents exist independently. Moving a district to another state can therefore leave assigned station rows pointing to the previous state.

The [3NF demonstration](normalization-demo.sql) copies catalogue data into three temporary PostgreSQL tables. The station table holds either a district or a direct state. Kedarnath and Guptkashi both resolve to Uttarakhand through Rudraprayag while storing no direct state. This is a demonstration of the proposed 3NF layout. [Execution output](evidence/normalization-results.txt)

## Alert history exception

An alert is an event with its own ID. The backend copies location labels, coordinates and basin so that a report still shows the context used at evaluation time after the source changes. It also records the emitted `alert_code`, which the service currently maps from `severity`. Retaining that value lets a past event preserve the code it emitted. These are intentional history copies. Alert telemetry, triggers and actions are stored in JSONB for event detail, and the station catalogue's normalization claim applies to its relational master data. [Alert persistence](../backend/src/services/alertEngine.service.js#L779)
