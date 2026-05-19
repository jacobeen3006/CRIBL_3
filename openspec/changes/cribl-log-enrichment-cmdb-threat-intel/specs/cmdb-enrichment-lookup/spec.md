## ADDED Requirements

### Requirement: Enrichment pipeline appends CMDB metadata to events with asset identifiers
The system SHALL provide a Cribl pipeline that performs a lookup against the CMDB lookup table and appends asset metadata fields (owner, environment, asset_criticality) to events that contain a matching asset identifier.

#### Scenario: Event with known asset identifier is enriched with CMDB data
- **WHEN** an event containing a hostname or IP address present in the CMDB lookup table enters the enrichment pipeline
- **THEN** the event SHALL have `cmdb.owner`, `cmdb.environment`, and `cmdb.asset_criticality` fields appended with values from the lookup table

#### Scenario: Event with unknown asset identifier passes through without enrichment
- **WHEN** an event's asset identifier does not match any entry in the CMDB lookup table
- **THEN** the event SHALL pass through unchanged and SHALL have an `_enrichment_miss` field set to `true`

#### Scenario: Event without an asset identifier passes through unchanged
- **WHEN** an event does not contain the expected asset identifier field
- **THEN** the pipeline SHALL NOT throw an error and SHALL pass the event through unchanged
