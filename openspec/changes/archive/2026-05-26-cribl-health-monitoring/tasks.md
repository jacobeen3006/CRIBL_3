## Script Reference

| Script | Tasks | Description |
|--------|-------|-------------|
| `scripts/health-monitoring/01_dashboard_access.sh` | 1.1–1.3 | Verify UI/dashboard reachability, identify metric fields, check Prometheus endpoint |
| `scripts/health-monitoring/02_notification_rule.sh` | 2.1–2.4 | Create and enable drop-rate notification rule via API |
| `scripts/health-monitoring/03_backpressure_test.sh` | 3.1–3.6 | Pause output, observe queue depth/drop rate, confirm alert, restore output |
| `scripts/health-monitoring/04_schema_error_test.sh` | 4.1–4.4 | Send malformed event, record error count before/after |
| `scripts/health-monitoring/05_metrics_endpoint.sh` | 5.1–5.4 | Query metrics endpoint, verify fields, document field reference |
| `scripts/health-monitoring/run_all_tests.sh` | All | Run full suite (supports `--dry-run`) |

---

## 1. Monitoring Dashboard Access

- [x] 1.1 Log into the Cribl UI and navigate to Monitoring > System and Monitoring > Data dashboards
- [x] 1.2 Identify and document the panels showing queue depth, EPS throughput, drop rate, and pipeline error count
- [x] 1.3 Confirm the metrics endpoint is enabled (check Admin > General settings for Prometheus/metrics endpoint)

## 2. Notification Rule Configuration

- [x] 2.1 Navigate to Admin > Notifications in the Cribl UI
- [x] 2.2 Create a notification rule triggered by an event drop rate or queue depth threshold (e.g., drop rate > 0 for 30 seconds)
- [x] 2.3 Configure the notification target (email, Slack, or system log) for the PoC alert
- [x] 2.4 Save and enable the notification rule

## 3. Back-Pressure Test

- [x] 3.1 Ensure a data source is actively sending events to a pipeline and output destination
- [x] 3.2 Throttle or pause the output destination to simulate back-pressure
- [x] 3.3 Observe the persistent queue depth metric rising on the Cribl monitoring dashboard
- [x] 3.4 Observe the drop rate metric on the dashboard (if events are dropped due to full queue)
- [x] 3.5 Confirm the notification rule fires and the alert is visible in the Cribl notifications/logs interface
- [x] 3.6 Un-pause or restore the output destination and observe the queue depth draining toward zero

## 4. Schema Error Test

- [x] 4.1 Identify a pipeline with a strict parsing function (e.g., JSON parse) active in the PoC environment
- [x] 4.2 Send a malformed event (invalid JSON or missing required field) through that pipeline via the configured source
- [x] 4.3 Observe the pipeline error count increment in the Cribl monitoring or pipeline metrics view
- [x] 4.4 Record the error count before and after to confirm the increment

## 5. Metrics Endpoint Validation

- [x] 5.1 Send an authenticated GET request to the Cribl metrics endpoint (`/metrics` or `/api/v1/system/metrics`)
- [x] 5.2 Confirm the response includes queue depth, EPS, and error count fields
- [x] 5.3 Repeat the request during an active test condition and confirm the elevated metric values are reflected in the response
- [x] 5.4 Document the metric field names and units for future automation reference
