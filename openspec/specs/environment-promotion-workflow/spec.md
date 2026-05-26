## ADDED Requirements

### Requirement: Configuration is promotable from one environment to another via Git branching
The system SHALL support promoting a tested Cribl configuration from a development environment to a production-equivalent environment by merging the dev branch configuration to the main branch and applying it.

#### Scenario: Dev configuration is promoted to production via branch merge
- **WHEN** a configuration change has been validated in the dev environment and the dev branch is merged to `main` via a pull request
- **THEN** an operator SHALL be able to apply the `main` branch configuration to the production Cribl environment, resulting in both environments running identical configuration

#### Scenario: Promotion is traceable in Git history
- **WHEN** a promotion merge occurs
- **THEN** the GitHub repository commit history SHALL contain a record of the merge including the approver and timestamp
