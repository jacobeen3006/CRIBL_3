## ADDED Requirements

### Requirement: Unmatched events are captured by a fallback route and not silently dropped
The system SHALL have a catch-all fallback route as the last route rule that matches any event not captured by a primary routing rule and delivers it to a fallback destination.

#### Scenario: Event not matching any primary rule is captured by fallback
- **WHEN** an event does not satisfy any primary routing rule filter expression
- **THEN** the fallback route SHALL capture the event and deliver it to the fallback destination

#### Scenario: Fallback destination allows post-hoc inspection of unmatched events
- **WHEN** an operator inspects the fallback destination after a mixed-format ingestion batch
- **THEN** all events that did not match primary rules SHALL be present and inspectable at the fallback destination

#### Scenario: No events are silently dropped during routing
- **WHEN** a mixed-format batch of events is ingested
- **THEN** the total event count across all destinations (including fallback) SHALL equal the total events ingested
