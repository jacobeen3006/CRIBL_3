## ADDED Requirements

### Requirement: Route normalised events to validation destination
The system SHALL route events processed by the schema-normalisation pipeline to a designated validation destination so that field alignment can be inspected.

#### Scenario: Normalised events reach the validation destination
- **WHEN** an event exits the schema-normalisation pipeline
- **THEN** it SHALL be delivered to the configured validation destination without further transformation

#### Scenario: Validation destination receives a complete sample batch
- **WHEN** a batch of mixed-source events is ingested
- **THEN** all events in the batch SHALL appear at the validation destination with ECS-compliant field names

#### Scenario: Schema alignment is verifiable by inspection
- **WHEN** an operator reviews events at the validation destination
- **THEN** the event output SHALL contain only ECS-named fields (plus any `_normalisation_gap`-tagged unmapped fields), enabling manual schema alignment verification
