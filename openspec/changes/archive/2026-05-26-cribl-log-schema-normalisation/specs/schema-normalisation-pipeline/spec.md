## ADDED Requirements

### Requirement: Pipeline maps raw log fields to ECS target schema
The system SHALL provide a Cribl Stream pipeline that renames and transforms raw incoming log fields to their ECS-equivalent field names using Eval and Rename pipeline functions.

#### Scenario: Syslog event is normalised to ECS fields
- **WHEN** a syslog event enters the schema-normalisation pipeline
- **THEN** the event's host field SHALL be mapped to `host.name`, the timestamp to `@timestamp`, and the message body to `message` per ECS specification

#### Scenario: Unmapped fields are preserved
- **WHEN** an incoming event contains fields that have no defined ECS mapping
- **THEN** those fields SHALL be retained in the event without modification and tagged with a `_normalisation_gap` marker

#### Scenario: Pipeline handles missing source fields gracefully
- **WHEN** an expected source field is absent from an incoming event
- **THEN** the pipeline SHALL NOT throw an error and SHALL continue processing the remaining fields
