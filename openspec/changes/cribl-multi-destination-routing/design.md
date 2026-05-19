## Context

Cribl Stream 4.14 is under PoC evaluation. The platform must prove it can replace or augment a single-destination forwarder with a multi-destination fan-out. Three destination types are in scope: a SIEM (for real-time alerting), a Data Lake (for long-term retention), and a Sandbox (for testing pipelines or new integrations without affecting production). Cribl's routing engine uses route rules evaluated top-down; the first matching rule wins unless cloning is configured.

## Goals / Non-Goals

**Goals:**
- Configure three output destinations (SIEM, Data Lake, Sandbox) in Cribl.
- Define routing rules that direct specific event types to each destination.
- Implement a fallback route to catch all unmatched events.
- Validate that events reach the correct destination(s) for a mixed-format ingestion batch.

**Non-Goals:**
- Load balancing or high-availability destination failover (PoC scope only).
- Real production SIEM/Data Lake credentials — test/dev endpoints are acceptable.
- Event deduplication across destinations.

## Decisions

### Decision 1: Routing mechanism — Cribl Routes with filter expressions

**Chosen**: Cribl's built-in routing engine using JavaScript filter expressions on route rules.

**Rationale**: Cribl Routes are the native, low-latency routing primitive. Filter expressions allow flexible matching on any event field (sourcetype, index, severity, etc.) without additional pipeline functions. No external routing logic is needed.

**Alternatives considered**:
- *Pipeline-based routing with multiple outputs*: Possible but couples routing logic to pipeline; harder to change independently.

### Decision 2: Fan-out to multiple destinations — Route cloning for SIEM + Data Lake

**Chosen**: Use Cribl's "clone" option on routes to send the same event to both SIEM and Data Lake for security events; Data Lake only for operational/verbose logs.

**Rationale**: Security events need real-time SIEM alerting AND long-term Data Lake retention. Cloning avoids having to ingest the same event twice at the source. Sandbox receives only a sampled subset.

### Decision 3: Fallback route — Dedicated fallback destination (flat-file or DevNull)

**Chosen**: A final catch-all route with filter `true` that routes unmatched events to a fallback flat-file destination.

**Rationale**: Prevents silent data loss. The flat-file destination allows post-hoc inspection of what was unmatched, enabling routing rule refinement.

## Risks / Trade-offs

- **Misrouted events due to incorrect filter expressions** → Mitigation: Test filter expressions against sample events in the Cribl UI before enabling routes in production.
- **Destination unavailability causing backpressure** → Mitigation: Configure Cribl persistent queues on each destination; acceptable for PoC.
- **Sandbox receiving sensitive production data** → Mitigation: Apply a sampling or redaction pipeline before the Sandbox route.

## Migration Plan

1. Create SIEM, Data Lake, Sandbox, and fallback destination configurations.
2. Define routing rules from most-specific to least-specific, with fallback last.
3. Connect a mixed-format source and ingest a test batch.
4. Inspect each destination to confirm correct event distribution.
5. Rollback: Remove routes; events stop flowing to new destinations; existing paths unaffected.

## Open Questions

- What are the SIEM, Data Lake, and Sandbox intake endpoint types for the PoC (e.g., Splunk HEC, S3, HTTP endpoint)?
- What field or criteria distinguishes a "security event" from an "operational log" for routing purposes?
- What sampling rate is acceptable for the Sandbox destination?
