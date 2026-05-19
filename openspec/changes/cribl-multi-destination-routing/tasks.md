## 1. Destination Configuration

- [ ] 1.1 Determine the intake endpoint type for each destination (SIEM, Data Lake, Sandbox) — e.g., Splunk HEC, S3, HTTP
- [ ] 1.2 Configure the SIEM output destination in Cribl with appropriate connection parameters
- [ ] 1.3 Configure the Data Lake output destination in Cribl
- [ ] 1.4 Configure the Sandbox output destination in Cribl with a sampling rate applied via a pre-Sandbox pipeline
- [ ] 1.5 Configure a fallback flat-file or DevNull destination for unmatched events
- [ ] 1.6 Test connectivity for all four destinations from the Cribl UI and confirm each reports success

## 2. Routing Rule Definition

- [ ] 2.1 Define the filter expression for "security events" (e.g., by sourcetype, index, or severity field value)
- [ ] 2.2 Define the filter expression for "operational logs"
- [ ] 2.3 Define the sampling filter for Sandbox events (e.g., `Math.random() < 0.1` for 10% sample)
- [ ] 2.4 Create a Cribl route for security events with clone enabled, targeting SIEM and Data Lake
- [ ] 2.5 Create a Cribl route for operational logs targeting Data Lake only
- [ ] 2.6 Create a Cribl route for Sandbox sampling targeting the Sandbox destination
- [ ] 2.7 Create the catch-all fallback route (filter: `true`) as the last rule, targeting the fallback destination
- [ ] 2.8 Verify route ordering in the Cribl UI (most-specific rules above fallback)

## 3. Mixed-Format Ingestion Test

- [ ] 3.1 Prepare a mixed-format log sample containing security events, operational logs, and at least one unclassified event type
- [ ] 3.2 Ingest the sample batch through the configured Cribl source
- [ ] 3.3 Confirm no pipeline errors are recorded during ingestion

## 4. Per-Destination Routing Validation

- [ ] 4.1 Inspect the SIEM destination and confirm only security events are present
- [ ] 4.2 Inspect the Data Lake destination and confirm both security events and operational logs are present
- [ ] 4.3 Inspect the Sandbox destination and confirm only a sampled subset of events is present
- [ ] 4.4 Inspect the fallback destination and confirm unmatched events are captured
- [ ] 4.5 Verify total event count across all destinations equals total events ingested (no silent drops)
