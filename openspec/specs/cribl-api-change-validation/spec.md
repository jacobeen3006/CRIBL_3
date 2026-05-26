## ADDED Requirements

### Requirement: Applied configuration changes are verifiable via API
The system SHALL allow an operator to confirm that a configuration change applied via the API is live in the Cribl environment by querying the relevant API endpoint and inspecting the returned configuration.

#### Scenario: GET after PATCH confirms the configuration change is live
- **WHEN** an operator sends a GET request to the pipeline API endpoint after a successful PATCH call
- **THEN** the API SHALL return the pipeline's current configuration reflecting the applied change

#### Scenario: API response is consistent with Cribl UI
- **WHEN** an operator retrieves pipeline configuration via API and also views the same pipeline in the Cribl UI
- **THEN** the pipeline attributes returned by the API SHALL match those displayed in the Cribl UI
