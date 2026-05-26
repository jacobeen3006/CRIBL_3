## ADDED Requirements

### Requirement: Enriched events are routed to an inspection destination
The system SHALL route events that have been processed by the enrichment pipeline to a designated inspection destination so that enrichment output can be verified.

#### Scenario: Enriched event reaches the inspection destination
- **WHEN** an event exits the enrichment pipeline
- **THEN** it SHALL be delivered to the configured inspection destination with all enrichment fields intact

#### Scenario: Inspector can distinguish enriched from unenriched events
- **WHEN** an operator reviews events at the inspection destination
- **THEN** enriched events SHALL contain `cmdb.*` and/or `ti.*` fields, and unmatched events SHALL carry `_enrichment_miss` or `_ti_miss` flags, enabling coverage assessment
