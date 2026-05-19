## Why

Raw log events contain asset identifiers (e.g., IP addresses, hostnames, device IDs) but lack the contextual metadata needed for effective security analysis. By enriching log data in-stream with ServiceNow CMDB asset records and threat intelligence feeds, Cribl Stream can append ownership, classification, and threat context directly to events before they reach downstream systems.

## What Changes

- Configure Cribl Stream lookup integrations for ServiceNow CMDB data (asset ownership, environment, criticality).
- Configure threat intelligence enrichment using an external TI feed (e.g., TAXII/STIX or a flat IP/domain reputation lookup).
- Build an enrichment pipeline that joins incoming log asset identifiers against the CMDB and TI lookups.
- Route enriched output to an inspection destination for validation.

## Capabilities

### New Capabilities

- `cmdb-enrichment-lookup`: Cribl lookup table or API-based enrichment that appends CMDB asset metadata (owner, environment, criticality) to events containing asset identifiers.
- `threat-intel-enrichment-lookup`: Cribl lookup table or API-based enrichment that appends threat intelligence context (reputation score, threat category) to events containing IP addresses or domain names.
- `enrichment-inspection-routing`: Routing rule that sends enriched events to an inspection destination for validating enrichment output.

### Modified Capabilities

<!-- No existing specs to modify — this is a new proof-of-concept workspace. -->

## Impact

- Cribl Stream pipeline configuration (new enrichment pipeline).
- Cribl lookup table configuration (CMDB and TI data sources).
- External dependencies: ServiceNow CMDB API or exported lookup file; threat intelligence feed (file or API).
- No upstream source changes required; enrichment is applied in-stream.
