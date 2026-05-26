## Context

Cribl Stream 4.14 is under evaluation as a log forwarding PoC. Security operations teams require enriched context on every log event to reduce analyst triage time. Two enrichment sources are in scope: ServiceNow CMDB (asset ownership and classification) and a threat intelligence feed (IP/domain reputation). Cribl's built-in Lookup function and GeoIP/enrichment capabilities are the primary mechanisms for in-stream enrichment.

## Goals / Non-Goals

**Goals:**
- Integrate ServiceNow CMDB data as a Cribl lookup source.
- Integrate a threat intelligence feed as a Cribl lookup source.
- Build a Cribl pipeline that enriches events with CMDB and TI data using asset identifiers present in the event.
- Validate enriched output at an inspection destination.

**Non-Goals:**
- Real-time CMDB API calls per event (lookup file approach preferred for PoC scale).
- Full production TI feed integration with automatic refresh.
- Enrichment of events that lack asset identifiers.

## Decisions

### Decision 1: Lookup mechanism — File-based lookup tables for PoC

**Chosen**: File-based CSV lookup tables loaded into Cribl, refreshed on a schedule.

**Rationale**: File-based lookups avoid network dependency on ServiceNow and TI APIs during PoC testing. They are easy to prepare from a CMDB export and a static TI feed snapshot. Cribl's Lookup pipeline function supports CSV file lookups natively.

**Alternatives considered**:
- *Live ServiceNow API enrichment*: Higher fidelity but adds latency and requires API credentials; deferred to production phase.
- *Redis-backed lookup*: Better performance at scale; unnecessary for PoC volumes.

### Decision 2: Enrichment pipeline — Dedicated pipeline with two sequential Lookup functions

**Chosen**: A single enrichment pipeline with a CMDB Lookup function followed by a TI Lookup function, each keyed on different fields.

**Rationale**: Separating enrichment into a dedicated pipeline keeps it composable. The CMDB lookup keys on hostname/IP; the TI lookup keys on source/destination IP and domain fields. Events flow through both lookups regardless of whether they match, preserving all events.

### Decision 3: Unmatched lookup handling — Retain events without enrichment, add a flag

**Chosen**: Events that do not match any lookup entry are passed through unchanged with an `_enrichment_miss` flag appended.

**Rationale**: Dropping unmatched events would cause data loss. Flagging them allows operators to quantify lookup coverage during PoC validation.

## Risks / Trade-offs

- **Stale lookup data** (CMDB/TI snapshot may be outdated) → Mitigation: Document snapshot date; plan for periodic refresh in production.
- **Lookup file size impacting Cribl memory** → Mitigation: Limit PoC lookup files to a representative subset of assets and TI indicators.
- **PII in CMDB data** → Mitigation: Export only non-sensitive asset attributes (owner team, environment, criticality); exclude personal contact details.

## Migration Plan

1. Export CMDB data as a CSV file; prepare a sample TI feed CSV.
2. Upload both CSV files as Cribl lookup tables.
3. Create the enrichment pipeline with Lookup functions referencing each table.
4. Add the enrichment pipeline to the existing route or create a new route.
5. Route enriched output to the inspection destination.
6. Rollback: Remove the enrichment pipeline from the route; events pass through unenriched.

## Open Questions

- Which CMDB fields should be included in the lookup export (e.g., owner, environment, asset criticality)?
- Which TI feed will be used for the PoC snapshot (e.g., MISP export, AbuseIPDB CSV)?
- Should the enrichment pipeline run before or after the schema normalisation pipeline?
