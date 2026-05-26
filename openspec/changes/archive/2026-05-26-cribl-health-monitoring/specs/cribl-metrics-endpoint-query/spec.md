## ADDED Requirements

### Requirement: Health metrics are retrievable programmatically via the Cribl metrics endpoint
The system SHALL expose a metrics endpoint that allows an operator to retrieve Cribl health metrics (queue depth, throughput, errors) programmatically via an authenticated HTTP request.

#### Scenario: Authenticated GET to metrics endpoint returns current health data
- **WHEN** an operator sends an authenticated GET request to the Cribl metrics API endpoint
- **THEN** the endpoint SHALL return a response containing current queue depth, EPS throughput, and error count metrics in a machine-readable format

#### Scenario: Metrics endpoint reflects test condition values
- **WHEN** a back-pressure or error test condition is active
- **THEN** the metrics endpoint response SHALL reflect the elevated queue depth or error count that is also visible on the monitoring dashboard
