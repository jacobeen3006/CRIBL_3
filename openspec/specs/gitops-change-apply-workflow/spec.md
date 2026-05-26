## ADDED Requirements

### Requirement: Configuration changes are applied to a Cribl environment via a Git workflow
The system SHALL support applying a Cribl configuration change from a Git branch to a Cribl environment through a pull request and merge process followed by a Cribl config apply operation.

#### Scenario: Config change on a feature branch is applied to Cribl after PR merge
- **WHEN** a configuration change is committed to a feature branch, a pull request is merged to `main`, and an operator applies the `main` branch config to the Cribl environment
- **THEN** the Cribl environment SHALL reflect the configuration change and the applied config SHALL match the `main` branch commit

#### Scenario: Unapproved configuration changes cannot be applied to production environment
- **WHEN** a configuration change exists only on a feature branch (not merged to `main`)
- **THEN** the Cribl production environment SHALL continue running the previous `main` branch configuration
