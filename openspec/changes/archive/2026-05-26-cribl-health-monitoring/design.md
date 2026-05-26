## Context

Cribl Stream 4.x provides a built-in monitoring UI (Monitoring > System and Data dashboards) showing per-worker and per-pipeline metrics including events-per-second (EPS), CPU/memory utilisation, persistent queue (PQ) depth, and event drop counts. It also exposes an internal metrics API (`/api/v1/system/metrics`) and optionally a Prometheus-compatible `/metrics` endpoint. The PoC will use the built-in dashboard as the primary validation surface, with the metrics endpoint as an optional secondary validation.

## Goals / Non-Goals

**Goals:**
- Access and interpret Cribl's built-in monitoring dashboard for queue depth, drop rates, and error metrics.
- Generate back-pressure and schema error test conditions to produce observable signals.
- Query the Cribl metrics endpoint to retrieve health data programmatically.
- Confirm Cribl surfaces an alert or notification when a health threshold is breached.

**Non-Goals:**
- Full integration with an external observability platform (Prometheus/Grafana) — optional stretch goal only.
- Configuring production-grade alerting pipelines (PagerDuty, OpsGenie, etc.).
- Performance benchmarking at production scale.

## Decisions

### Decision 1: Primary monitoring surface — Cribl built-in dashboard

**Chosen**: Cribl's built-in Monitoring dashboards (Monitoring > System and Monitoring > Data) as the primary PoC validation surface.

**Rationale**: No additional tooling required. Dashboards show queue depth, EPS, drops, and errors in real time. Sufficient for PoC demonstration.

**Alternatives considered**:
- *Prometheus + Grafana scraping Cribl metrics endpoint*: More powerful but adds infrastructure complexity; deferred to production phase.

### Decision 2: Back-pressure generation — Throttle the output destination to below input rate

**Chosen**: Reduce the output destination's bandwidth/rate cap or pause the destination to simulate back-pressure and observe queue depth rising.

**Rationale**: Safe, reversible, and directly observable. Pausing or throttling an output causes Cribl's persistent queue to fill, which is visible on the monitoring dashboard.

### Decision 3: Schema error generation — Send a malformed event through a pipeline with strict parsing

**Chosen**: Send an event with a missing required field or invalid JSON to a pipeline that has a strict parsing function (e.g., JSON parse) and observe the error metric increment.

**Rationale**: Easiest way to generate a schema/parsing error without modifying the PoC data sources. Error counts appear in the Cribl pipeline monitoring view.

### Decision 4: Alert validation — Cribl built-in notifications

**Chosen**: Configure a Cribl system notification rule (Admin > Notifications) triggered by a drop rate or queue depth threshold, and observe the alert during the test.

**Rationale**: Cribl has built-in notification rules for health thresholds. Demonstrating one alert fires during the test condition validates the alerting capability.

## Risks / Trade-offs

- **Test conditions affecting other PoC flows** → Mitigation: Run health monitoring tests in an isolated Cribl worker group or time-box them to avoid impacting concurrent PoC steps.
- **Back-pressure test filling disk if PQ is enabled** → Mitigation: Use a small PQ size limit for the test; monitor disk usage.
- **Metrics endpoint not enabled by default** → Mitigation: Check Cribl Admin > General settings for metrics endpoint; enable if required.

## Migration Plan

1. Confirm Cribl monitoring dashboard access and identify the relevant metric panels.
2. Configure a test notification rule in Cribl for queue depth or drop rate threshold.
3. Generate back-pressure: throttle/pause output destination; observe queue depth metric.
4. Generate schema error: send a malformed event; observe error metric increment.
5. Confirm notification fires during the test condition.
6. Restore normal operation: un-pause/un-throttle the destination.

## Open Questions

- Is the Cribl metrics API endpoint (`/metrics`) enabled on the PoC instance?
- What is the acceptable queue depth or drop rate threshold for the notification rule?
- Should a Prometheus scrape be demonstrated as a stretch goal?
