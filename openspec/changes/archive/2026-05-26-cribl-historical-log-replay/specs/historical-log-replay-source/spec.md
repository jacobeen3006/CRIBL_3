## ADDED Requirements

### Requirement: Cribl source reads historical log files from data lake storage for replay
The system SHALL provide a Cribl Collector source configured to read historical log files from a defined data lake storage path, supporting time-range filtering and a configurable throughput rate limit.

#### Scenario: Replay source reads files within the configured time range
- **WHEN** a replay job is initiated with a defined storage path and time range
- **THEN** the Cribl Collector source SHALL read only the log files whose key/path matches the time range and SHALL NOT read files outside that range

#### Scenario: Replay throughput is capped by the configured rate limit
- **WHEN** the replay source is processing historical files
- **THEN** the event throughput SHALL not exceed the configured events-per-second limit

#### Scenario: Replayed events are routed to the test destination
- **WHEN** the replay source emits events
- **THEN** those events SHALL be delivered to the designated test destination and SHALL NOT be forwarded to any production destination
