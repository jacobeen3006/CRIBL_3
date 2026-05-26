## Why

A single-destination log forwarding architecture creates a critical dependency on one downstream system and cannot satisfy the varied retention, analytics, and compliance needs of a modern security platform. Cribl Stream must demonstrate the ability to fan out log events to multiple destinations (SIEM, Data Lake, Sandbox) simultaneously, with defined routing rules per log type and a safe fallback for unmatched events.

## What Changes

- Configure multiple output destinations in Cribl Stream: SIEM, Data Lake, and Sandbox.
- Define routing rules that match log events by type, source, or field criteria and direct them to the appropriate destination(s).
- Implement a fallback route to capture unmatched events and prevent data loss.
- Ingest mixed-format logs to validate per-destination routing behaviour.

## Capabilities

### New Capabilities

- `multi-destination-outputs`: Configuration of SIEM, Data Lake, and Sandbox output destinations in Cribl Stream.
- `event-routing-rules`: Cribl routing rules that match events by criteria (log type, source, field value) and route them to one or more destinations.
- `unmatched-event-fallback`: A catch-all fallback route that captures events not matched by any primary routing rule, preventing data loss.

### Modified Capabilities

<!-- No existing specs to modify — this is a new proof-of-concept workspace. -->

## Impact

- Cribl Stream route and destination configuration (new destinations and routes).
- No upstream source changes required; routing is applied in-stream.
- Downstream systems (SIEM, Data Lake, Sandbox) must have intake endpoints available for PoC testing.
