## 1. Destination Configuration

- [x] 1.1 Determine the intake endpoint type for each destination (SIEM, Data Lake, Sandbox) — e.g., Splunk HEC, S3, HTTP
- [x] 1.2 Configure the SIEM output destination in Cribl with appropriate connection parameters
- [x] 1.3 Configure the Data Lake output destination in Cribl
- [x] 1.4 Configure the Sandbox output destination in Cribl with a sampling rate applied via a pre-Sandbox pipeline
- [x] 1.5 Configure a fallback flat-file or DevNull destination for unmatched events
- [x] 1.6 Test connectivity for all four destinations from the Cribl UI and confirm each reports success

## 2. Routing Rule Definition

- [x] 2.1 Define the filter expression for "security events" (e.g., by sourcetype, index, or severity field value)
- [x] 2.2 Define the filter expression for "operational logs"
- [x] 2.3 Define the sampling filter for Sandbox events (e.g., `Math.random() < 0.1` for 10% sample)
- [x] 2.4 Create a Cribl route for security events with clone enabled, targeting SIEM and Data Lake
- [x] 2.5 Create a Cribl route for operational logs targeting Data Lake only
- [x] 2.6 Create a Cribl route for Sandbox sampling targeting the Sandbox destination
- [x] 2.7 Create the catch-all fallback route (filter: `true`) as the last rule, targeting the fallback destination
- [x] 2.8 Verify route ordering in the Cribl UI (most-specific rules above fallback)

## 3. Mixed-Format Ingestion Test

- [x] 3.1 Prepare a mixed-format log sample containing security events, operational logs, and at least one unclassified event type
- [x] 3.2 Ingest the sample batch through the configured Cribl source
- [x] 3.3 Confirm no pipeline errors are recorded during ingestion

## 4. Per-Destination Routing Validation

- [x] 4.1 Inspect the SIEM destination and confirm only security events are present
- [x] 4.2 Inspect the Data Lake destination and confirm both security events and operational logs are present
- [x] 4.3 Inspect the Sandbox destination and confirm only a sampled subset of events is present
- [x] 4.4 Inspect the fallback destination and confirm unmatched events are captured
- [x] 4.5 Verify total event count across all destinations equals total events ingested (no silent drops)
