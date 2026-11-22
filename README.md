# Cloudburst Prediction System

A weather monitoring and cloudburst risk assessment prototype for the **Indian Himalayan Region**. The dashboard brings together location search, hourly forecasts, rainfall analysis, weather risk maps and location-based alerts. A separate Python pipeline trains and evaluates cloudburst classifiers on a Himalayan weather benchmark.

This disaster management project is under development.

## Features

- **Weather dashboard.** View current conditions, hourly forecasts and recent rainfall for priority Himalayan stations or a city found through the location search.
- **Rainfall and risk analysis.** Inspect precipitation intensity and accumulation, pressure changes, humidity and other weather signals. Compare risk thresholds using the available profiles.
- **World risk map.** Browse monitoring points, inspect regional risk and switch on a heat map.
- **Early warning alerts.** Evaluate weather inputs against configurable rules, review severity and affected locations, and acknowledge or resolve alerts.
- **Himalayan station catalogue.** Look up stations by ID, district, basin or map bounds. The PostgreSQL seed contains **13 state-level regions, 42 districts and 48 monitoring locations**.

## Architecture

```mermaid
flowchart LR
    UI["React dashboard"] --> API["Express API"]
    API --> Weather["Open-Meteo forecast and archive APIs"]
    API --> StationDB["PostgreSQL station catalogue and alert history"]
    API --> AlertState["In-memory alert lifecycle"]
    CSV["Himalayan benchmark CSV"] --> Train["Python and scikit-learn pipeline"]
    Train --> Artifacts["Model and evaluation artifacts"]
    Artifacts -->|Evaluation metadata| API
```

The React app uses Vite and Tailwind CSS, with Leaflet for map views. Express fetches forecast and archive data from Open-Meteo, normalizes the response, and calculates rainfall summaries and risk indicators. The live risk calculations run in JavaScript. The Python pipeline handles model training, evaluation and artifact-based inference separately.

## Run locally

Use **Node.js 22.12 or later**, npm and Bun. Internet access is needed for live weather data and map tiles. PostgreSQL is optional for browsing seeded stations and required for the database demonstrations and alert history persistence.

### Dashboard and full API

From the repository root, start the standalone Express API in one terminal.

```sh
npm ci --prefix backend
PORT=5001 npm --prefix backend start
```

In another terminal, install the dashboard dependencies and start Vite pointed at the API.

```sh
bun install --no-save
VITE_API_URL=http://localhost:5001 bun run vite --host 127.0.0.1 --port 5173
```

Open http://127.0.0.1:5173. The standalone server provides the full API, including the alert routes.

For a single-process preview, run `bun run dev` and open http://localhost:3000. This entry point serves the dashboard together with the location, weather and Himalayan catalogue routes. Use the two-terminal setup to try the alert center.

### Connect PostgreSQL

Create a local PostgreSQL database and export the connection settings in the **API terminal** before starting Express. Use either `DATABASE_URL` or the `PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD` and `PGDATABASE` settings that match your server.

```sh
export PGHOST=127.0.0.1 PGPORT=5432 PGDATABASE=cloudburst_de PGSSLMODE=disable
createdb "$PGDATABASE"
PORT=5001 npm --prefix backend start
```

Verify initialization from another terminal.

```sh
curl -fsS http://localhost:5001/api/himalayan/status
```

The first catalogue request applies the schema and seeds an empty catalogue. Look for `connected: true` for live PostgreSQL. Otherwise, station reads can continue using the bundled catalogue. Alert reads and lifecycle state use process memory, with asynchronous PostgreSQL writes for history when a connection is configured.

### Check and build the dashboard

```sh
bun run lint
bun run build
```

The lint command runs the TypeScript check. The Vite build writes the dashboard to `dist/`. Set `VITE_API_URL` before building if you serve the dashboard and API from different origins.

## API examples

| Request | Result |
| --- | --- |
| `GET /api/health` | API health status. |
| `GET /api/weather?lat=30.7346&lon=79.0669` | Weather, forecast and risk information near Kedarnath. |
| `GET /api/weather/historical?lat=30.7346&lon=79.0669&startDate=YYYY-MM-DD&endDate=YYYY-MM-DD` | Historical weather for a coordinate and date range. |
| `GET /api/weather/rainfall-analytics?lat=30.7346&lon=79.0669` | Rainfall intensity, accumulation and event analysis. |
| `GET /api/weather/threshold-profiles` | Available risk threshold profiles. |
| `GET /api/locations/search?q=Kedarnath` | Location search results. |
| `GET /api/himalayan/ihr-loc-kedarnath` | Seeded station details, with district and state context. |
| `GET /api/himalayan/lookup?q=Kedarnath` | Matches in the Himalayan station catalogue. |
| `GET /api/alerts/summary` | Counts and status summary from the standalone alert service. |
| `POST /api/alerts/evaluate` | Evaluate a location and its weather readings against alert rules. |

To try a station lookup and a map bounds query without fetching live weather, run:

```sh
curl -fsS http://localhost:5001/api/himalayan/ihr-loc-kedarnath
curl -fsS 'http://localhost:5001/api/himalayan/bbox?minLat=30.5&maxLat=30.8&minLon=79.0&maxLon=79.6&limit=5'
```

## Data Engineering

The [Data Engineering submission](DE/README.md) includes the PostgreSQL implementation and reproducible demonstrations.

- The [ER diagram](DE/ER_DIAGRAM.md) describes state, district, station and alert entities. The [normalization walkthrough](DE/NORMALIZATION.md) explains the implemented hierarchy and demonstrates a proposed 3NF station layout in temporary tables.
- The [schema](backend/src/db/schema.sql) and [seed data](backend/src/db/seed.sql) are the same SQL files used by the Express backend.
- The [12 SQL operations](DE/queries.sql) show location lookup, filtering, joins, aggregation, data changes and a check constraint rejecting invalid data. Output is available in the [SQL transcript](DE/evidence/sql-results.txt).
- The [backend walkthrough](DE/demo-backend.mjs) uses simulated weather to create, acknowledge and resolve an alert, and independently verifies the writes in PostgreSQL. [API and SQL transcript](DE/evidence/backend-results.txt)

## Machine learning

The Python pipeline generates or reads hourly data for Himalayan locations, builds features such as rolling rainfall totals and pressure trends, and evaluates classifiers using a chronological train, validation and test split. The checked-in report identifies a balanced random forest as the selected model. The benchmark includes simulated weather and very few positive test cases, so its scores measure performance on that benchmark. [ML pipeline](ml/README.md) · [Evaluation report](ml/artifacts/evaluation_report.md)

Use the Python predictor in `ml/predict.py` for inference with the saved scikit-learn artifact. The Express `/api/weather/ml-predict` endpoint computes a JavaScript score from weather inputs. The `/api/weather/ml-model-info` endpoint reads the exported model metadata.

## Repository layout

| Path | Purpose |
| --- | --- |
| [`src/`](src/) | React dashboard and map components used by the root Vite app. |
| [`frontend/`](frontend/) | Separate frontend package with its own Vite entry point. |
| [`backend/`](backend/) | Standalone Express API, weather and alert services, and database files. |
| [`server.ts`](server.ts) | Combined local Express and Vite development entry point. |
| [`ml/`](ml/) | Dataset, feature engineering, model training, evaluation and inference. |
| [`DE/`](DE/) | Database design, SQL exercises and verification evidence. |

## License

Distributed under the [Apache License 2.0](LICENSE).
