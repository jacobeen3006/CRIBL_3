## ADDED Requirements

### Requirement: Test conditions produce observable back-pressure and schema error health signals
The system SHALL allow an operator to generate controlled back-pressure and schema error conditions that produce observable metric changes in the Cribl monitoring interface.

#### Scenario: Throttling an output destination causes observable queue depth increase
- **WHEN** an operator throttles or pauses an output destination while events continue to flow from a source
- **THEN** the Cribl monitoring dashboard SHALL display an increasing persistent queue depth for the affected worker

#### Scenario: Sending a malformed event causes an observable error metric increment
- **WHEN** an operator sends an event with a missing required field or invalid format through a pipeline with a strict parsing function
- **THEN** the pipeline's error count metric SHALL increment by at least one in the Cribl monitoring view

#### Scenario: Restoring normal conditions causes queue depth to drain
- **WHEN** an operator un-throttles or re-enables the output destination after a back-pressure test
- **THEN** the persistent queue depth SHALL decrease as buffered events are delivered and SHALL return toward zero
