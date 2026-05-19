## 1. Data Lake Access Verification

- [ ] 1.1 Confirm the storage type for the data lake (S3, Azure Blob, local filesystem) and the historical log file format
- [ ] 1.2 Verify Cribl worker nodes have read-only access credentials for the data lake storage path
- [ ] 1.3 Identify and document the storage path and key prefix pattern for the target time window of historical logs
- [ ] 1.4 Confirm the time window scope for the PoC replay (e.g., 1 hour of data)

## 2. Replay Source Configuration

- [ ] 2.1 Create a Cribl Collector source (S3 or filesystem) named `historical-log-replay`
- [ ] 2.2 Configure the storage path and time-range filter (key prefix or glob pattern) for the PoC time window
- [ ] 2.3 Set the events-per-second rate limit on the replay source to a safe PoC value
- [ ] 2.4 Configure the source to apply the appropriate pipeline for the historical log format

## 3. Test Destination Configuration

- [ ] 3.1 Configure a dedicated test destination for replayed events (separate from production SIEM/Data Lake)
- [ ] 3.2 Create a Cribl route that directs events from the replay source to the test destination

## 4. Replay Execution

- [ ] 4.1 Initiate the replay job manually from the Cribl UI
- [ ] 4.2 Confirm the replay source begins reading files from the configured path and time range

## 5. Replay Monitoring and Validation

- [ ] 5.1 Observe real-time event throughput in the Cribl monitoring dashboard during replay
- [ ] 5.2 Confirm the throughput does not exceed the configured rate limit
- [ ] 5.3 Wait for replay completion and confirm the monitoring interface shows the job as complete
- [ ] 5.4 Record the total event count processed as reported by Cribl
- [ ] 5.5 Inspect the test destination to confirm replayed events are present and correctly formatted
- [ ] 5.6 Check the Cribl monitoring or logs interface for any file-level errors during replay and document findings
