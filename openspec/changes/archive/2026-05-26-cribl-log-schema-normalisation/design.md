## Context

Cribl Stream 4.14 is being evaluated as a proof-of-concept log forwarding solution. Log events arriving from heterogeneous sources carry vendor-specific field names and structures that do not align with standard schemas. Without normalisation, downstream SIEM and data lake systems cannot reliably correlate, search, or alert on the data.

This design covers the pipeline and routing configuration required to map raw incoming log fields to a chosen target schema — ECS (Elastic Common Schema), OCSF (Open Cybersecurity Schema Framework), or UDM (Unified Data Model) — and to verify alignment at a validation destination.

## Goals / Non-Goals

**Goals:**
- Define the Cribl pipeline structure for field mapping using Eval and Rename functions.
- Select and justify the target schema for the PoC.
- Define the routing path from source → normalisation pipeline → validation destination.
- Establish a validation approach to confirm schema alignment.

**Non-Goals:**
- Production rollout or multi-tenant configuration.
- Automated schema compliance enforcement (manual inspection is sufficient for PoC).
- Mapping every possible log source — a representative subset will be used.

## Decisions

### Decision 1: Target Schema — ECS as primary, with OCSF as secondary consideration

**Chosen**: ECS (Elastic Common Schema)

**Rationale**: ECS is the most widely adopted open schema for security and observability events. It has strong tooling support and is well-documented. For the PoC, ECS provides the richest set of reference field definitions to validate against.

**Alternatives considered**:
- *OCSF*: Strong for multi-vendor security events; may be adopted in a later phase.
- *UDM*: Google SecOps-specific; relevant only if Chronicle is a target destination.

### Decision 2: Mapping mechanism — Cribl Eval + Rename functions in a dedicated pipeline

**Chosen**: A dedicated normalisation pipeline using Eval (for derived/computed fields) and Rename (for direct field renames).

**Rationale**: Separating normalisation into its own pipeline keeps source-specific parsing pipelines clean and makes the mapping logic independently testable. The pipeline can be cloned per source type or parameterised with lookup tables.

**Alternatives considered**:
- *Inline in source pipeline*: Simpler but harder to maintain as source count grows.
- *External lookup/enrichment*: Overkill for field renaming; adds latency.

### Decision 3: Validation destination — Cribl DevNull + S3/filesystem sample output

**Chosen**: Route normalised events to a Cribl DevNull destination during development; switch to a flat-file or S3 sample destination for spot-checking.

**Rationale**: DevNull allows rapid iteration without side effects. Switching to a file-based destination for a sample batch lets the team inspect field names in transformed output.

## Risks / Trade-offs

- **Incomplete source field coverage** → Mitigation: Start with 2-3 representative log source types; document unmapped fields as known gaps.
- **Schema version drift** (ECS updates) → Mitigation: Pin ECS version reference document used during PoC; note version in pipeline description.
- **Performance impact of Eval functions on high-volume streams** → Mitigation: Acceptable for PoC scale; benchmark in later phase.

## Migration Plan

1. Deploy new normalisation pipeline in a non-production Cribl worker group.
2. Connect a sample source (e.g., syslog) to the normalisation pipeline via a route.
3. Point output to the validation destination.
4. Inspect sample output; iterate on mapping rules.
5. Rollback: Remove the route; raw events continue to flow through existing pipelines unchanged.

## Open Questions

- Which three log source types will be used as representative samples for the PoC?
- Will the validation destination need to write to a shared location accessible to all reviewers?
