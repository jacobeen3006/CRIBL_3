## Context

Cribl Stream 4.x exposes a REST API (OpenAPI-documented at `/api/v1`) for managing all configuration objects. Authentication uses OAuth2 client credentials (client ID + secret) to obtain a bearer token, or local auth with username/password. The API covers CRUD operations for pipelines, routes, sources, destinations, and worker groups. For the PoC, API calls will be made using `curl` or a REST client (e.g., Postman) to demonstrate the programmatic management workflow.

## Goals / Non-Goals

**Goals:**
- Authenticate to the Cribl API and obtain a valid bearer token.
- Retrieve pipeline and route configuration via API GET calls.
- Apply a non-destructive configuration change (e.g., update a pipeline description or add a comment field) via API PATCH/PUT.
- Confirm the change is reflected by querying the API again.

**Non-Goals:**
- Full automation pipeline or CI/CD integration.
- API-based management of worker group deployments or system administration.
- Scripted bulk config management (single-call demonstration is sufficient for PoC).

## Decisions

### Decision 1: Authentication mechanism — OAuth2 client credentials flow

**Chosen**: OAuth2 client credentials (client ID + secret) to obtain a short-lived bearer token.

**Rationale**: This is the recommended authentication method for Cribl API programmatic access. It avoids embedding username/password credentials in scripts and supports token expiry and rotation.

**Alternatives considered**:
- *Local auth (username/password)*: Simpler for PoC but not recommended for any automated use; credentials would be in plaintext.

### Decision 2: API client — curl / Postman for PoC demonstration

**Chosen**: `curl` commands (or equivalent Postman collection) for all API calls.

**Rationale**: No code dependencies; immediately demonstrable; results are human-readable. A Postman collection can be saved as a PoC artefact.

**Alternatives considered**:
- *Python script using requests library*: More reusable but adds scripting overhead not required for PoC.

### Decision 3: Config change scope — Non-destructive metadata update

**Chosen**: Update the description field of an existing pipeline as the test config change.

**Rationale**: A metadata-only change is reversible, non-disruptive, and clearly observable in the API response. It demonstrates the full API lifecycle without risk to the PoC environment.

## Risks / Trade-offs

- **API token exposure in shell history or logs** → Mitigation: Use environment variables for tokens; avoid logging the Authorization header value.
- **API rate limiting or session expiry during PoC** → Mitigation: Re-authenticate before each PoC session; note token TTL.
- **API endpoint availability** → Mitigation: Confirm the Cribl API port (default 9000) is accessible from the operator's network before the PoC session.

## Migration Plan

1. Provision API client credentials in Cribl (Admin > API Keys or Auth settings).
2. Authenticate and obtain a bearer token.
3. Perform GET calls to retrieve pipeline and route config.
4. Perform PATCH/PUT call to apply a test config change.
5. Perform GET to confirm the change is live.
6. Rollback: Perform another PATCH/PUT to revert the description change.

## Open Questions

- Will client credential (OAuth2) authentication be available on the PoC Cribl instance, or is local auth required?
- Is the Cribl API port (9000) accessible from the operator's workstation in the PoC network?
- Should the PoC produce a reusable Postman collection as a deliverable?
