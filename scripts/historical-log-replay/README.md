# Historical Log Replay — PoC Scripts

Bash scripts for verifying the Cribl historical log replay capability end-to-end.

## Prerequisites

- `curl` and `jq` installed on the target workstation
- Cribl Stream 4.x running at `CRIBL_URL` with API access
- Access to the source storage (S3 bucket or filesystem path)
- `config.env` populated from `config.env.example`

## Setup

```bash
cp config.env.example config.env
# Edit config.env with your Cribl credentials and storage settings
chmod 600 config.env
chmod +x *.sh
```

## Configuration (`config.env`)

| Variable | Description |
|---|---|
| `CRIBL_URL` | Cribl Stream base URL (e.g. `http://cribl-leader:9000`) |
| `CRIBL_CLIENT_ID` | Username (local auth) or OAuth2 client ID |
| `CRIBL_CLIENT_SECRET` | Password or OAuth2 client secret |
| `CRIBL_GROUP` | Worker group name (e.g. `default`) |
| `STORAGE_TYPE` | `s3` or `filesystem` |
| `STORAGE_BUCKET` | S3 bucket name (ignored for filesystem) |
| `STORAGE_PATH` | S3 prefix or filesystem directory path |
| `KEY_PREFIX_PATTERN` | File glob/prefix to narrow the time window |
| `LOG_FORMAT` | Raw/JSON/syslog — matched to pipeline |
| `AWS_ACCESS_KEY_ID` | AWS key ID (if using S3 with key auth) |
| `AWS_SECRET_ACCESS_KEY` | AWS secret key |
| `AWS_REGION` | AWS region (e.g. `us-east-1`) |
| `REPLAY_EPS_LIMIT` | Maximum allowed EPS during replay |
| `TEST_DESTINATION_ID` | ID of the dedicated test output destination |
| `TEST_PIPELINE_ID` | Optional pipeline to apply during replay |

## Running

```bash
# Run the full suite
./run_all_tests.sh

# Run from a specific step (if earlier steps already passed)
./run_all_tests.sh --from 3

# Run individual scripts
./01_data_lake_access.sh
./02_replay_source_config.sh
./03_destination_route_config.sh
./04_replay_execution.sh
./05_replay_monitoring.sh
```

## Script Overview

| Script | Tasks | Purpose |
|---|---|---|
| `01_data_lake_access.sh` | 1.1–1.4 | Verify storage credentials, path, and time-window scope |
| `02_replay_source_config.sh` | 2.1–2.4 | Create/update Cribl Collector source with rate limit |
| `03_destination_route_config.sh` | 3.1–3.2 | Verify test destination and create routing rule |
| `04_replay_execution.sh` | 4.1–4.2 | Initiate replay job and confirm initial file reading |
| `05_replay_monitoring.sh` | 5.1–5.6 | Monitor throughput, confirm completion, check for errors |

## State Files

Runtime state is written to the script directory:

| File | Contents |
|---|---|
| `.replay_source_id` | Cribl source ID saved by `02_replay_source_config.sh` |
| `.replay_job_id` | Job ID saved by `04_replay_execution.sh` |
| `.replay_results` | Key-value results summary written by `05_replay_monitoring.sh` |

These files are excluded from version control via `.gitignore`.

## Key Design Decisions

- **Rate limiting**: EPS is capped via `throttleRatePerSec` on the Collector source to avoid saturating pipelines.
- **Test isolation**: All replayed events are routed exclusively to the `TEST_DESTINATION_ID` (defaults to DevNull if not configured) — production destinations are not affected.
- **Safe initiation**: Replay job dispatch uses the Cribl jobs API with a manual UI fallback if the endpoint returns an error.
- **Completion detection**: The monitoring script polls job status; completion can also be confirmed manually from the Cribl UI.
