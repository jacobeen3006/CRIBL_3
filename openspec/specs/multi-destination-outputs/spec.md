## ADDED Requirements

### Requirement: SIEM, Data Lake, and Sandbox output destinations are configured
The system SHALL have three distinct output destinations configured in Cribl Stream: one for a SIEM, one for a Data Lake, and one for a Sandbox environment.

#### Scenario: All three destinations are reachable from Cribl
- **WHEN** an operator tests connectivity for each configured output destination
- **THEN** all three destinations SHALL report a successful connection test in the Cribl UI

#### Scenario: Each destination is independently configurable
- **WHEN** the connection parameters for one destination are updated
- **THEN** the other two destinations SHALL remain unaffected
