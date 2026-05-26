## 1. API Access Prerequisites

- [x] 1.1 Confirm the Cribl API port (default 9000) is accessible from the operator's workstation
- [x] 1.2 Provision API client credentials in Cribl (Admin > API Keys): record the client ID and store the secret securely
- [x] 1.3 Identify the Cribl API base URL (e.g., `https://<cribl-leader>:9000/api/v1`)
- [x] 1.4 Set the client ID and secret as environment variables (`CRIBL_CLIENT_ID`, `CRIBL_CLIENT_SECRET`) to avoid plaintext in command history

## 2. Authentication

- [x] 2.1 Send a POST request to the Cribl token endpoint (`/api/v1/auth/login` or OAuth2 token URL) with the client credentials
- [x] 2.2 Confirm a 200 OK response containing an `access_token` bearer token
- [x] 2.3 Set the token as an environment variable (`CRIBL_TOKEN`) for use in subsequent calls
- [x] 2.4 Confirm that a request with invalid credentials returns a 401 response

## 3. Configuration Retrieval via API

- [x] 3.1 Send an authenticated GET request to retrieve the list of configured pipelines (`/api/v1/m/default/pipelines`)
- [x] 3.2 Confirm the response contains the expected pipelines in JSON format
- [x] 3.3 Send an authenticated GET request to retrieve the list of configured routes (`/api/v1/m/default/routes`)
- [x] 3.4 Confirm the response contains the expected routes in JSON format
- [x] 3.5 Confirm that an unauthenticated GET request returns 401

## 4. Configuration Change via API

- [x] 4.1 Select a target pipeline for the test change (e.g., `normalise-to-ecs`)
- [x] 4.2 Send an authenticated PATCH request to update the pipeline's description field with a test value
- [x] 4.3 Confirm a 200 OK response and that the response body reflects the updated description
- [x] 4.4 Confirm that a malformed JSON payload returns a 400 response

## 5. Change Validation

- [x] 5.1 Send a GET request to retrieve the updated pipeline and confirm the description field matches the applied value
- [x] 5.2 Open the Cribl UI and verify the pipeline description matches the API-returned value
- [x] 5.3 Revert the description change via a second PATCH request to restore the original value
- [x] 5.4 Document the API call sequence used as a reference for future automation
