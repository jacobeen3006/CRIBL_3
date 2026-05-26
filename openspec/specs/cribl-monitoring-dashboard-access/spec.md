## ADDED Requirements

### Requirement: Operator can access Cribl monitoring dashboards showing queue depth, drop rates, and error metrics
The system SHALL provide access to Cribl's built-in monitoring dashboards displaying real-time metrics for queue depth, event drop rates, and pipeline parsing/schema errors.

#### Scenario: Monitoring dashboard displays queue depth
- **WHEN** an operator navigates to the Cribl monitoring dashboard during active data flow
- **THEN** the dashboard SHALL display the current persistent queue depth for the active worker group

#### Scenario: Monitoring dashboard displays event drop rate
- **WHEN** events are being dropped due to a full queue or destination unavailability
- **THEN** the monitoring dashboard SHALL display a non-zero drop rate metric

#### Scenario: Monitoring dashboard displays pipeline error count
- **WHEN** a pipeline encounters a parsing or schema error while processing an event
- **THEN** the monitoring dashboard or pipeline metrics view SHALL display an incremented error count
