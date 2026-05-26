## 1. Data Lake Access Verification

- [x] 1.1 Confirm the storage type for the data lake (S3, Azure Blob, local filesystem) and the historical log file format
- [x] 1.2 Verify Cribl worker nodes have read-only access credentials for the data lake storage path
- [x] 1.3 Identify and document the storage path and key prefix pattern for the target time window of historical logs
- [x] 1.4 Confirm the time window scope for the PoC replay (e.g., 1 hour of data)

## 2. Replay Source Configuration

- [x] 2.1 Create a Cribl Collector source (S3 or filesystem) named `historical-log-replay`
- [x] 2.2 Configure the storage path and time-range filter (key prefix or glob pattern) for the PoC time window
- [x] 2.3 Set the events-per-second rate limit on the replay source to a safe PoC value
- [x] 2.4 Configure the source to apply the appropriate pipeline for the historical log format

## 3. Test Destination Configuration

- [x] 3.1 Configure a dedicated test destination for replayed events (separate from production SIEM/Data Lake)
- [x] 3.2 Create a Cribl route that directs events from the replay source to the test destination

## 4. Replay Execution

- [x] 4.1 Initiate the replay job manually from the Cribl UI
- [x] 4.2 Confirm the replay source begins reading files from the configured path and time range

## 5. Replay Monitoring and Validation

- [x] 5.1 Observe real-time event throughput in the Cribl monitoring dashboard during replay
- [x] 5.2 Confirm the throughput does not exceed the configured rate limit
- [x] 5.3 Wait for replay completion and confirm the monitoring interface shows the job as complete
- [x] 5.4 Record the total event count processed as reported by Cribl
- [x] 5.5 Inspect the test destination to confirm replayed events are present and correctly formatted
- [x] 5.6 Check the Cribl monitoring or logs interface for any file-level errors during replay and document findings
