## Context

Cribl Stream stores its configuration as JSON files on the leader node's filesystem (under `$CRIBL_HOME/local/cribl/`). These files include pipeline definitions, route tables, source/destination configurations, and pack settings. Cribl Stream 4.x also supports Git-based configuration management natively through its UI (Admin > Version Control), allowing a Cribl leader to push/pull configuration to/from a remote Git repository. The PoC will use this native Git integration backed by GitHub.

## Goals / Non-Goals

**Goals:**
- Configure Cribl's native Git integration to sync configuration to a GitHub repository.
- Demonstrate an end-to-end GitOps change: edit config in Git → apply to Cribl environment.
- Demonstrate environment promotion: apply a config from a dev branch to a staging/prod branch.
- Demonstrate rollback: revert to a previous commit's configuration.

**Non-Goals:**
- Full CI/CD pipeline automation (GitHub Actions triggers are out of scope for PoC).
- Multi-worker-group configuration management.
- Secret management for destination credentials (handled separately).

## Decisions

### Decision 1: Git integration mechanism — Cribl native Git integration (UI-based)

**Chosen**: Cribl Stream's built-in Git integration (Admin > Version Control > Remote) pointed at a GitHub repository.

**Rationale**: Native integration requires no external tooling. Cribl handles serialisation, commit, push, and pull directly. For PoC, UI-driven operations are sufficient to demonstrate the workflow.

**Alternatives considered**:
- *Direct filesystem rsync to Git repo*: Fragile; bypasses Cribl's config-locking mechanisms.
- *Cribl API + external script*: More automatable but higher setup overhead for PoC.

### Decision 2: Branching strategy — `main` as stable/production, feature branches for changes

**Chosen**: A simple branching model: `main` = production-equivalent config, `dev` = development/test config, feature branches for individual changes.

**Rationale**: Mirrors conventional GitOps practice. Cribl's Git UI supports switching between branches, enabling environment-specific configs on separate branches.

### Decision 3: Environment promotion — Manual PR merge from dev branch to main

**Chosen**: Promote a change from `dev` to `main` via a GitHub pull request with a required review.

**Rationale**: PR-based promotion provides an audit trail and enforces peer review. Sufficient for PoC; can be automated with GitHub Actions later.

## Risks / Trade-offs

- **Cribl UI config changes bypassing Git** → Mitigation: Establish a team convention that all config changes are committed to Git; UI-only changes should be avoided.
- **Merge conflicts in Cribl config JSON** → Mitigation: Keep changes small and well-scoped; use feature branches per change.
- **GitHub token/credential management** → Mitigation: Use a GitHub App or PAT with least-privilege scope (repo read/write only); store in Cribl secrets manager.

## Migration Plan

1. Create or designate a GitHub repository and directory for Cribl config storage.
2. Configure Cribl's Git integration with the GitHub repo URL and credentials.
3. Perform an initial config export (commit all current config to `main`).
4. Make a test config change on a `dev` branch; raise a PR; merge to `main`.
5. Apply the `main` branch config back to the Cribl environment via the UI.
6. Verify the config change is live.
7. Rollback demo: revert the merge commit on `main`; re-apply the previous commit's config to Cribl.

## Open Questions

- Which GitHub repository and directory path will be used for Cribl config storage?
- Will a GitHub App or a PAT be used for Cribl's Git integration credentials?
- How many Cribl environments are in scope for the PoC promotion demo (e.g., dev + prod only)?
