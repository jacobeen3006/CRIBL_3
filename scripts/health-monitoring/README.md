# Cribl Health Monitoring — Test Scripts

Automated test scripts for the `cribl-health-monitoring` PoC change.
These scripts must be run from a **Linux/macOS workstation** (or WSL) that
has network access to the target Cribl Stream instance.

## Prerequisites

| Tool  | Purpose                     |
|-------|-----------------------------|
| bash  | Shell interpreter (4+)      |
| curl  | HTTP requests to Cribl API  |
| jq    | JSON parsing                |

## Setup

1. Copy the configuration template:
   ```bash
   cp config.env.example config.env
   ```
2. Edit `config.env` and fill in all values (Cribl URL, credentials, output/pipeline IDs).
3. Make scripts executable:
   ```bash
   chmod +x *.sh
   ```

## Configuration variables

| Variable                  | Description                                                 |
|---------------------------|-------------------------------------------------------------|
| `CRIBL_URL`               | Base URL of the Cribl Stream leader (e.g. `https://cribl.example.com:9000`) |
| `CRIBL_CLIENT_ID`         | OAuth2 client ID (Admin > API Keys) or local admin username |
| `CRIBL_CLIENT_SECRET`     | OAuth2 client secret or local admin password                |
| `CRIBL_GROUP`             | Worker group name (use `default` for single-instance)       |
| `TEST_OUTPUT_ID`          | ID of the output destination to pause for the back-pressure test |
| `TEST_PIPELINE_ID`        | ID of the pipeline with a strict JSON parse function        |
| `ALERT_THRESHOLD_SECONDS` | Seconds of sustained drop rate before alert fires (default 30) |
| `ALERT_TARGET_TYPE`       | Notification target: `log`, `email`, or `slack`             |

## Scripts

| Script                    | Tasks    | Description                                              |
|---------------------------|----------|----------------------------------------------------------|
| `01_dashboard_access.sh`  | 1.1–1.3  | Verify Cribl UI and monitoring dashboard reachability; check metrics endpoint |
| `02_notification_rule.sh` | 2.1–2.4  | Create and enable a drop-rate notification rule via API  |
| `03_backpressure_test.sh` | 3.1–3.6  | Pause output destination, observe queue depth and drop rate, restore destination |
| `04_schema_error_test.sh` | 4.1–4.4  | Send malformed event to pipeline, confirm error count increment |
| `05_metrics_endpoint.sh`  | 5.1–5.4  | Query metrics API, verify fields, document field names   |
| `run_all_tests.sh`        | All      | Run all 5 scripts in sequence                            |

## Running the full suite

```bash
./run_all_tests.sh
```

### Dry-run (list steps without executing)

```bash
./run_all_tests.sh --dry-run
```

## Runtime state files

These files are created at runtime and excluded from Git:

| File                         | Purpose                                    |
|------------------------------|--------------------------------------------|
| `.notification_rule_id`      | ID of the created notification rule (for cross-script reference) |
| `.original_output_config`    | Saved output destination config before back-pressure pause (auto-deleted on restore) |

## Important notes

- **Task 3.2 (pause output):** The script pauses `TEST_OUTPUT_ID` via the Cribl API and auto-restores it in task 3.6. If the script is interrupted mid-test, manually re-enable the destination in Cribl UI > Routing > Outputs.
- **Task 4.2 (malformed event injection):** Automatic injection requires a reachable HTTP Collector input. If not available, the script prints manual steps and pauses for confirmation.
- **Task 3.5 (alert visibility):** Whether the alert appears depends on the Cribl version and whether a `/notifications/fired` API endpoint exists. Manual verification in Cribl UI > Admin > Notifications is always recommended.
