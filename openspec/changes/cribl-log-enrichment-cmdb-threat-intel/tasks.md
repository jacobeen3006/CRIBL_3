## 1. Data Preparation

- [ ] 1.1 Export ServiceNow CMDB asset records as a CSV file with fields: asset_identifier (hostname/IP), owner, environment, asset_criticality
- [ ] 1.2 Obtain a threat intelligence feed snapshot as a CSV file with fields: indicator (IP/domain), reputation_score, threat_category
- [ ] 1.3 Review and sanitise both CSV files to remove any PII or sensitive contact information

## 2. Cribl Lookup Table Configuration

- [ ] 2.1 Upload the CMDB CSV as a Cribl lookup table named `cmdb-assets`
- [ ] 2.2 Upload the TI feed CSV as a Cribl lookup table named `threat-intel-indicators`
- [ ] 2.3 Verify both lookup tables are loaded and queryable in the Cribl UI

## 3. Enrichment Pipeline Configuration

- [ ] 3.1 Create a new Cribl pipeline named `enrich-cmdb-threat-intel`
- [ ] 3.2 Add a Lookup function keyed on the asset identifier field, referencing the `cmdb-assets` table, outputting `cmdb.owner`, `cmdb.environment`, `cmdb.asset_criticality`
- [ ] 3.3 Add an Eval function to set `_enrichment_miss = true` when the CMDB lookup returns no match
- [ ] 3.4 Add a second Lookup function keyed on IP/domain fields, referencing the `threat-intel-indicators` table, outputting `ti.reputation_score`, `ti.threat_category`
- [ ] 3.5 Add an Eval function to set `_ti_miss = true` when the TI lookup returns no match
- [ ] 3.6 Verify the pipeline does not error on events missing the asset identifier or IP/domain fields

## 4. Inspection Destination and Route Setup

- [ ] 4.1 Configure an inspection destination (flat-file or S3) for enriched event output
- [ ] 4.2 Create or update a Cribl route to pass events through the `enrich-cmdb-threat-intel` pipeline to the inspection destination
- [ ] 4.3 Ingest a sample batch of logs containing known CMDB asset identifiers and known TI indicator IPs

## 5. Enrichment Validation

- [ ] 5.1 Inspect the output at the inspection destination and confirm `cmdb.*` fields are present on matched events
- [ ] 5.2 Confirm `ti.*` fields are present on events matching TI indicators
- [ ] 5.3 Confirm `_enrichment_miss` and `_ti_miss` flags appear on unmatched events
- [ ] 5.4 Confirm no pipeline errors were recorded during the sample ingestion run
- [ ] 5.5 Document enrichment coverage: percentage of events matched in CMDB lookup and TI lookup
