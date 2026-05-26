## ADDED Requirements

### Requirement: Operator can apply a configuration change to Cribl via API
The system SHALL allow an operator to apply a configuration change (e.g., update a pipeline attribute) to the Cribl environment programmatically using an authenticated REST API PATCH or PUT call.

#### Scenario: PATCH request updates a pipeline attribute
- **WHEN** an operator sends an authenticated PATCH request to the pipeline API endpoint with an updated description field
- **THEN** the API SHALL return a 200 OK response and the pipeline's description SHALL reflect the new value

#### Scenario: Invalid configuration payload is rejected
- **WHEN** an operator sends a PATCH request with a malformed JSON payload
- **THEN** the API SHALL return a 400 Bad Request response and the existing configuration SHALL remain unchanged
