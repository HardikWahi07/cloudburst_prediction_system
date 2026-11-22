# Cloudburst Prediction System data engineering

The PostgreSQL database stores the Himalayan monitoring catalogue and recorded early-warning events. The Express API uses the catalogue to resolve a station, filter a map viewport, search by basin or place name, and summarize district coverage.

## Database selection

PostgreSQL fits the structured station, district and state data. Foreign keys enforce the hierarchy, SQL joins retrieve geographic context, and a transaction loads the reference tables together. The workload is predominantly reads over **13 state-level regions, 42 districts and 48 seeded stations**, with occasional registry changes and a growing alert history. JSONB accommodates varying alert metrics, trigger details and recommended actions in the same database. Open-Meteo forecasts are fetched by the weather service. The model training data lives separately in the repository.

MongoDB also supports flexible event documents. A document-first catalogue would still need to reference districts and states or keep repeated geographic metadata in sync across station documents. PostgreSQL supports the catalogue relationships through declarative foreign keys and handles the variable alert details with JSONB.

## Deliverables

| Requirement | Evidence |
| --- | --- |
| Entity attributes, keys and cardinalities | [ER diagram](ER_DIAGRAM.md) |
| 1NF, 2NF, 3NF and dependency analysis | [Normalization](NORMALIZATION.md), [3NF SQL example](normalization-demo.sql) and [3NF execution output](evidence/normalization-results.txt) |
| Implemented PostgreSQL schema | [Runnable schema](schema.sql) and [canonical backend schema](../backend/src/db/schema.sql) |
| Sample records | [Runnable sample data](sample-data.sql) and [canonical backend seed](../backend/src/db/seed.sql) |
| 12 executed project queries | [Queries](queries.sql) and [PostgreSQL output](evidence/sql-results.txt) |
| Express and PostgreSQL integration | [Runnable API walkthrough](demo-backend.mjs) and [HTTP and SQL evidence](evidence/backend-results.txt) |

## Run the implementation

Use a disposable local PostgreSQL database so you can show the simulated alert and query outputs. These commands assume a PostgreSQL server is already running locally and your connection settings allow database creation. Set the connection variables for both Express and `psql`.

```sh
export PGHOST=127.0.0.1 PGPORT=5432 PGDATABASE=cloudburst_de PGSSLMODE=disable
createdb "$PGDATABASE"
npm ci --prefix backend
PORT=5501 node backend/src/index.js &
de_backend_pid=$!
```

The first catalogue request applies the canonical schema and seeds an empty database. Run the walkthrough in the same shell so Express and `psql` use the same connection variables.

```sh
curl -fsS --retry 5 --retry-connrefused http://127.0.0.1:5501/api/himalayan/status
psql -X -f DE/queries.sql
psql -X -f DE/normalization-demo.sql
node DE/demo-backend.mjs
kill "$de_backend_pid"
```

For a SQL-only setup, `psql -X -f DE/schema.sql -f DE/sample-data.sql` builds and populates the same schema. Queries 9 through 12 roll back their changes. Query 12 deliberately triggers a database check. The API walkthrough leaves one simulated, resolved alert in the demo database for inspection.

## Query walkthrough

| Query | Project use and observed result on seeded data |
| --- | --- |
| 01 | Load Kedarnath for a forecast request. It resolves to Rudraprayag, Uttarakhand at 3,583 m. |
| 02 | Select stations inside map bounds and sort by elevation. Kedarnath, Badrinath, Joshimath and Guptkashi appear. |
| 03 | Find extreme-risk stations above 3,000 m in Uttarakhand. Kedarnath and Badrinath qualify. |
| 04 | Summarize elevation and telemetry coverage. All 48 seeded stations have active telemetry. Mean elevation rounds to 1,721 m. |
| 05 | Identify well-covered districts with grouping and `HAVING`. Five districts have at least three stations. Chamoli has four. |
| 06 | Use a subquery to find Uttarakhand stations above the state mean. The highest five are Kedarnath, Badrinath, Gangotri, Munsyari and Nainital. |
| 07 | Find districts with no registered station using a left join. Bageshwar and Pauri Garhwal qualify. |
| 08 | Rank districts within each state by vulnerability. Kullu leads Himachal Pradesh at 95 and Rudraprayag leads Uttarakhand at 98. |
| 09 | Register a temporary monitoring station in Rudraprayag. PostgreSQL returns the new ID with High risk and telemetry active. |
| 10 | Apply a risk reassessment and outage flag. The station changes to Extreme risk with telemetry inactive. |
| 11 | Retire the temporary station. PostgreSQL returns the one deleted ID. |
| 12 | Reject a vulnerability score of 101 for Chamoli. PostgreSQL emits SQLSTATE `23514` and the original score remains 96. |

## Database and backend integration

The Express controllers call service functions that bind request values to PostgreSQL placeholders through a shared `pg` pool. Station reads join state and district tables. The bounding-box controller validates coordinate bounds and ordering. Station reads can fall back to bundled seed data if PostgreSQL is unavailable. The walkthrough checks `connected: true` and independently queries the database to verify alert writes. [Pool](../backend/src/db/postgres.js) · [Station service](../backend/src/services/himalayan.service.js) · [Alert service](../backend/src/services/alertEngine.service.js)

| Operation | Endpoint and verification |
| --- | --- |
| Insert | `POST /api/alerts/evaluate` evaluates simulated rainfall. PostgreSQL records a critical alert with its rainfall snapshot. |
| Retrieve | `GET /api/himalayan/:id` returns a station with district and state labels. `GET /api/alerts/:id` reads the simulated alert from the running service. |
| Update | `POST /api/alerts/:id/acknowledge` and `POST /api/alerts/:id/resolve` change its status. The walkthrough checks both PostgreSQL updates. |
| Delete | Station retirement is demonstrated with a direct SQL `DELETE` in query 11. The current station and alert APIs have no delete route. |

The database enforces unique state codes, required fields, valid foreign keys and district vulnerability from 0 through 100. Primary keys reject duplicate IDs, and the seed and alert upsert statements explicitly handle same-ID conflicts. Bounds checking for geographic inputs happens in the application. The seed uses `BEGIN` and `COMMIT` to load all reference tables together.

Alert evaluation, acknowledgement and resolution attempt asynchronous PostgreSQL writes. The walkthrough waits for each database result before proceeding. Alert listing, cooldown and lifecycle coordination use process-local state. The existing dashboard's curated priority selector is separate from the administrative station catalogue.

## Indexes and growth

Primary-key indexes support point lookups. B-trees on `(latitude, longitude)` and `elevation_m` support coordinate-range and elevation queries. Indexes on district and state foreign keys support hierarchy lookups. The alert table has indexes for location, status and severity, trigger time, and state and basin. A general-purpose JSONB index would add write cost for queries the current application rarely performs.

The app limits catalogue result sizes and pools up to 10 PostgreSQL connections per backend process. Weather request caching reduces calls to the forecast provider. At higher load, measure provider latency, connection usage and alert query plans. A shared weather cache and database-backed alert lifecycle would remove per-process bottlenecks. Time partitioning becomes worth measuring if alert retention makes the history table large. The current database uses one PostgreSQL instance.
