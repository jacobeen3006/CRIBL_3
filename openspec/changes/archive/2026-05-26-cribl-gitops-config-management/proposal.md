## Why

Manual, UI-driven configuration changes to Cribl Stream are not auditable, repeatable, or promotable across environments. Adopting GitOps practices — where Cribl configuration is stored in GitHub and applied through a controlled change process — enables auditability, peer review, environment promotion, and rollback using standard Git workflows.

## What Changes

- Export Cribl Stream configuration (pipelines, routes, destinations, sources) to a GitHub repository.
- Establish a GitOps workflow for applying controlled configuration changes via Git pull requests.
- Define a process for promoting configuration between environments (e.g., dev → staging → production).
- Validate rollback to a previous configuration version using Git history.

## Capabilities

### New Capabilities

- `cribl-config-git-export`: Process for exporting Cribl Stream configuration artifacts to a GitHub repository, establishing the source-of-truth for configuration.
- `gitops-change-apply-workflow`: Workflow for applying a configuration change from a Git branch to a Cribl environment via the Cribl API or UI import.
- `environment-promotion-workflow`: Process for promoting a tested configuration from one Cribl environment to another using Git branches or tags.
- `config-rollback-workflow`: Process for reverting a Cribl environment to a previous configuration version using Git history.

### Modified Capabilities

<!-- No existing specs to modify — this is a new proof-of-concept workspace. -->

## Impact

- GitHub repository: a repository (or directory within the existing repo) must be designated as the Cribl config store.
- Cribl Stream: configuration export/import mechanism must be accessible (UI or API).
- Requires agreement on branching strategy and environment naming conventions.
