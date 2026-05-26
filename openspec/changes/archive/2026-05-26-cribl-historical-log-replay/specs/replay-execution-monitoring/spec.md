## ADDED Requirements

### Requirement: Replay execution is observable through Cribl monitoring
The system SHALL provide observable replay job progress including event throughput rate, number of files processed, and job completion status via the Cribl monitoring interface.

#### Scenario: Operator can observe replay throughput in real time
- **WHEN** a replay job is in progress
- **THEN** the Cribl monitoring dashboard SHALL display the current events-per-second throughput for the replay source

#### Scenario: Operator can determine when replay has completed
- **WHEN** all files in the configured replay scope have been processed
- **THEN** the Cribl monitoring interface SHALL indicate the replay job has completed and SHALL show the total event count processed

#### Scenario: Replay errors are surfaced in the monitoring interface
- **WHEN** the replay source encounters an unreadable or malformed file
- **THEN** the error SHALL be recorded and visible in the Cribl monitoring or logs interface without stopping the entire replay job
