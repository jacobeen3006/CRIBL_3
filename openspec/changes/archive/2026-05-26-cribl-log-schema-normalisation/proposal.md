## Why

Log data ingested from diverse sources arrives in non-standard field formats, making downstream analytics and correlation in SIEM/data lake tools unreliable. Normalising to a well-known schema (ECS, OCSF, or UDM) ensures consistent field naming and structure across all log sources during the Cribl Stream 4.14 proof-of-concept evaluation.

## What Changes

- Configure Cribl Stream pipelines with schema-mapping functions to translate raw log fields to ECS/OCSF/UDM target fields.
- Define field mapping rules per log source type (e.g., syslog, Windows Event, cloud audit).
- Route normalised output to a validation destination for schema alignment checks.
- Validate that transformed events conform to the target schema structure.

## Capabilities

### New Capabilities

- `schema-normalisation-pipeline`: Cribl pipeline that maps incoming raw log fields to a target schema (ECS, OCSF, or UDM) using Eval and Rename functions.
- `schema-validation-routing`: Routing rule that sends normalised events to a designated validation destination to confirm schema alignment.

### Modified Capabilities

<!-- No existing specs to modify — this is a new proof-of-concept workspace. -->

## Impact

- Cribl Stream pipeline configuration (new pipelines and routes).
- Output destination configuration (validation/test destination).
- No upstream source changes required; schema mapping is applied in-stream.
