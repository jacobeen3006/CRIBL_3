## ADDED Requirements

### Requirement: Operator can retrieve Cribl pipeline and route configuration via API
The system SHALL allow an operator holding a valid bearer token to retrieve the current configuration of pipelines and routes via Cribl REST API GET calls.

#### Scenario: GET request returns the list of configured pipelines
- **WHEN** an operator sends an authenticated GET request to the Cribl pipelines API endpoint
- **THEN** the API SHALL return a JSON array of all configured pipelines including their IDs, names, and function definitions

#### Scenario: GET request returns the list of configured routes
- **WHEN** an operator sends an authenticated GET request to the Cribl routes API endpoint
- **THEN** the API SHALL return a JSON array of all configured routes including their filter expressions and output destinations

#### Scenario: Unauthenticated GET request is rejected
- **WHEN** an operator sends a GET request without a valid bearer token
- **THEN** the API SHALL return a 401 Unauthorized response
