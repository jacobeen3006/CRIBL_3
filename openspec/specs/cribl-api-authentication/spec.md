## ADDED Requirements

### Requirement: Operator can obtain a valid Cribl API bearer token using client credentials
The system SHALL provide a mechanism for an operator to authenticate to the Cribl REST API using OAuth2 client credentials and receive a valid bearer token for subsequent API calls.

#### Scenario: Successful authentication returns a bearer token
- **WHEN** an operator sends a POST request to the Cribl token endpoint with a valid client ID and secret
- **THEN** the API SHALL return a JSON response containing a `access_token` field with a valid bearer token and a `token_type` of `Bearer`

#### Scenario: Invalid credentials are rejected
- **WHEN** an operator sends a POST request with an incorrect client secret
- **THEN** the API SHALL return a 401 Unauthorized response and SHALL NOT issue a token
