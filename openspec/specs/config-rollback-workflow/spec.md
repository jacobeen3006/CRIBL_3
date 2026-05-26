## ADDED Requirements

### Requirement: Cribl configuration can be rolled back to a previous version using Git history
The system SHALL support reverting a Cribl environment to a previous known-good configuration by identifying the target commit in Git history and applying it to the Cribl environment.

#### Scenario: Rollback restores the previous configuration version in Cribl
- **WHEN** an operator identifies a previous known-good commit in the GitHub repository and applies that commit's configuration to the Cribl environment
- **THEN** the Cribl environment SHALL run the configuration from the target commit and the rollback SHALL be recorded as a new commit in the Git history

#### Scenario: Rollback is auditable
- **WHEN** a rollback is performed
- **THEN** the GitHub repository SHALL contain a commit or revert record identifying which version was restored and when
