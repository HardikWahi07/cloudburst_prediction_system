import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { randomUUID } from "node:crypto";
import { setTimeout } from "node:timers/promises";

const origin = process.env.DE_API_ORIGIN || "http://127.0.0.1:5501";

async function request(method, path, body) {
  const response = await fetch(origin + path, {
    method,
    headers: body ? { "Content-Type": "application/json" } : undefined,
    body: body ? JSON.stringify(body) : undefined,
    signal: AbortSignal.timeout(10000),
  });
  const data = await response.json();
  assert.equal(response.status, 200, JSON.stringify(data));
  assert.equal(data.success, true, JSON.stringify(data));
  console.log(method, path, "->", response.status);
  return data;
}

async function verifyPersistedAlert(id, state, operator = "") {
  let result = "";
  for (let attempt = 0; attempt < 20; attempt += 1) {
    result = execFileSync(
      "psql", ["-X", "-At", "-v", "ON_ERROR_STOP=1", "-v", "alert_id=" + id],
      {
        encoding: "utf8",
        input: `
          SELECT status, severity, metrics_snapshot ->> 'rainRate1h',
                 COALESCE(resolved_by, acknowledged_by, '')
          FROM early_warning_alerts
          WHERE id = :'alert_id';
        `,
      },
    ).trim();
    if (result === [state, "CRITICAL", "105", operator].join("|")) {
      console.log("  psql ->", result.replace(/\|$/, ""));
      return;
    }
    await setTimeout(150);
  }
  assert.fail("Expected persisted status " + state + ", last row was " + result);
}

const status = await request("GET", "/api/himalayan/status");
assert.equal(status.connected, true, "Start the demo backend with a live demo database.");
console.log(" ", status.engine, "|", status.mode);

const station = (await request("GET", "/api/himalayan/ihr-loc-kedarnath")).location;
assert.equal(station.district_name, "Rudraprayag");
assert.equal(station.state_name, "Uttarakhand");
console.log(" ", [station.name, station.district_name, station.state_name, station.elevation_m + " m"].join(" | "));

const evaluated = await request("POST", "/api/alerts/evaluate", {
  location: {
    id: "de-sim-" + randomUUID(),
    name: station.name + " (DE simulation)",
    district: station.district_name,
    state: station.state_name,
    latitude: Number(station.latitude),
    longitude: Number(station.longitude),
    elevationM: station.elevation_m,
    basin: station.basin,
  },
  telemetry: { rainRate: 105 },
});
assert.equal(evaluated.triggered, true);
const alertPath = "/api/alerts/" + encodeURIComponent(evaluated.alert.id);
await verifyPersistedAlert(evaluated.alert.id, "ACTIVE");
const readback = await request("GET", alertPath);
assert.equal(readback.alert.status, "ACTIVE");

await request("POST", alertPath + "/acknowledge", {
  acknowledgedBy: "DE Demo Operator",
  notes: "Simulated rainfall for the data engineering demo",
});
await verifyPersistedAlert(evaluated.alert.id, "ACKNOWLEDGED", "DE Demo Operator");

await request("POST", alertPath + "/resolve", {
  resolvedBy: "DE Demo Operator",
  reason: "Simulation complete",
});
await verifyPersistedAlert(evaluated.alert.id, "RESOLVED", "DE Demo Operator");
