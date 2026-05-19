## ADDED Requirements

### Requirement: Cribl surfaces an alert or notification when a health threshold is breached
The system SHALL fire a configured notification when a monitored health metric (queue depth or drop rate) exceeds a defined threshold during a test condition.

#### Scenario: Drop rate threshold breach triggers a Cribl notification
- **WHEN** the event drop rate exceeds the configured notification threshold during a back-pressure test
- **THEN** Cribl SHALL fire the configured notification rule and the alert SHALL be visible in the Cribl notifications or logs interface

#### Scenario: Notification is not fired when metrics are within normal bounds
- **WHEN** all health metrics are within their configured thresholds during normal operation
- **THEN** Cribl SHALL NOT fire the health notification rule
