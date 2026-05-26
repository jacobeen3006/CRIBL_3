## ADDED Requirements

### Requirement: Enrichment pipeline appends threat intelligence context to events with IP or domain fields
The system SHALL perform a lookup against the threat intelligence lookup table and append TI context fields (ti.reputation_score, ti.threat_category) to events containing IP addresses or domain names present in the TI feed.

#### Scenario: Event with a known malicious IP is enriched with TI data
- **WHEN** an event contains a source or destination IP address that matches an entry in the TI lookup table
- **THEN** the event SHALL have `ti.reputation_score` and `ti.threat_category` fields appended with values from the lookup table

#### Scenario: Event with an IP not in TI feed passes through with enrichment miss flag
- **WHEN** an event's IP address does not match any TI lookup entry
- **THEN** the event SHALL pass through unchanged with `_ti_miss` set to `true`

#### Scenario: TI enrichment runs after CMDB enrichment in the same pipeline
- **WHEN** an event has been processed by the CMDB Lookup function
- **THEN** the TI Lookup function SHALL run next in the same pipeline, and both sets of enrichment fields SHALL be present in the output event if both lookups match
