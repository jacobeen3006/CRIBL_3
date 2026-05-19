## Context

Cribl Stream 4.14 supports replaying stored log data through its S3 (or filesystem) source with a scheduled or on-demand reader. Historical logs in the data lake are stored as compressed flat files (e.g., gzip JSON lines or raw text) partitioned by date. The replay mechanism reads these files, applies the configured pipelines, and forwards events to a downstream destination — identical to live ingestion but sourced from storage.

## Goals / Non-Goals

**Goals:**
- Configure a Cribl source that reads from a data lake storage path for replay.
- Define replay parameters: storage path, time range filter, and throughput rate limit.
- Route replayed events to a test destination (not production SIEM/Data Lake).
- Verify replay execution and completion using Cribl's monitoring interface.

**Non-Goals:**
- Full production-scale replay of all historical data.
- Deduplication of replayed events against already-ingested events in downstream systems.
- Automated replay scheduling (manual initiation is sufficient for PoC).

## Decisions

### Decision 1: Replay source type — S3 source (or filesystem) with collector mode

**Chosen**: Cribl S3 Collector source (or filesystem collector if data lake is locally mounted), configured in scheduled/on-demand mode.

**Rationale**: Cribl's Collector sources are designed for batch/replay ingestion from object storage. They support time-range filtering via object key prefix patterns and built-in rate limiting. This is the idiomatic Cribl approach for historical replay.

**Alternatives considered**:
- *Scripted input reading files and piping to Cribl*: More fragile; bypasses Cribl's built-in collector controls.

### Decision 2: Rate limiting — Configurable events-per-second cap on the replay source

**Chosen**: Set an events-per-second (EPS) limit on the replay source to avoid overwhelming downstream systems during PoC.

**Rationale**: Unthrottled replay can saturate test destinations or exhaust Cribl worker resources. A configurable EPS cap allows safe testing.

### Decision 3: Replay destination — Dedicated test destination separate from production

**Chosen**: A dedicated test destination (e.g., a separate S3 bucket prefix or HTTP endpoint) is used for replayed events.

**Rationale**: Prevents replayed historical events from contaminating live production data in SIEM or Data Lake.

## Risks / Trade-offs

- **Large historical data volume causing extended replay time** → Mitigation: Scope the PoC replay to a small time window (e.g., 1 hour of data).
- **Duplicate event processing if replay runs multiple times** → Mitigation: Document the risk; implement deduplication in a later phase.
- **Storage access permissions** → Mitigation: Verify Cribl worker IAM role/credentials have read access to the data lake path before initiating replay.

## Migration Plan

1. Verify Cribl workers have read access to the data lake storage path.
2. Identify a small time-bounded subset of historical log files for the PoC.
3. Configure the Cribl Collector source with path, time range, and rate limit.
4. Configure the test destination.
5. Initiate replay manually from the Cribl UI.
6. Monitor progress via the Cribl monitoring dashboard.
7. Rollback: Stop the collector job; no state is modified in the data lake.

## Open Questions

- What is the storage type for the data lake in this PoC (S3, Azure Blob, local filesystem)?
- What file format are the historical logs stored in (gzip JSON, raw syslog, Parquet)?
- What time window of historical data will be used for the PoC replay?
