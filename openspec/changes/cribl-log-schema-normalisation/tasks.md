## 1. Cribl Environment Preparation

- [ ] 1.1 Verify Cribl Stream 4.14 worker group is running and accessible via UI
- [ ] 1.2 Identify and document the 2-3 representative log source types to be used in the PoC (e.g., syslog, Windows Event Log, cloud audit log)
- [ ] 1.3 Confirm ECS version reference document to pin for the PoC (e.g., ECS 8.x)

## 2. Schema Mapping Pipeline Configuration

- [ ] 2.1 Create a new Cribl pipeline named `normalise-to-ecs`
- [ ] 2.2 Add Rename function entries mapping source-specific field names to ECS equivalents (e.g., `host` → `host.name`, timestamp field → `@timestamp`)
- [ ] 2.3 Add Eval function to tag events with unmapped fields using `_normalisation_gap` marker
- [ ] 2.4 Add Eval function to ensure missing source fields do not cause pipeline errors (null-safe expressions)
- [ ] 2.5 Save and commit pipeline configuration

## 3. Validation Destination Setup

- [ ] 3.1 Create a DevNull output destination in Cribl for initial iteration
- [ ] 3.2 Create a flat-file or S3 output destination for sample output inspection
- [ ] 3.3 Configure the sample destination to write a human-readable format (e.g., JSON lines)

## 4. Source Ingestion and Route Configuration

- [ ] 4.1 Configure a Cribl source for each representative log source type
- [ ] 4.2 Create a Cribl route that directs events from the test sources through the `normalise-to-ecs` pipeline to the validation destination
- [ ] 4.3 Ingest a representative batch of logs with non-standard fields

## 5. Schema Alignment Validation

- [ ] 5.1 Inspect events at the validation destination and confirm ECS field names are present
- [ ] 5.2 Identify any unmapped fields and verify they carry the `_normalisation_gap` tag
- [ ] 5.3 Document schema coverage: list mapped fields, unmapped fields, and any gaps
- [ ] 5.4 Confirm no pipeline errors occurred during ingestion of events with missing source fields
