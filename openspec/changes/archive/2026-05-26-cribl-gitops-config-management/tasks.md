## Automation Scripts

All testing tasks below are automated by bash scripts located in `scripts/gitops/`. The scripts are designed to run from the **target testing workstation** — not from this development machine. Before executing any script, copy `scripts/gitops/config.env.example` to `scripts/gitops/config.env` on the target workstation and fill in all values. See `scripts/gitops/README.md` for full setup instructions.

| Script | Automates Tasks |
|--------|----------------|
| `00_preflight_check.sh` | Prerequisites and connectivity checks |
| `01_github_repo_setup.sh` | 1.1 – 1.4 |
| `02_cribl_git_config.sh` | 2.1 – 2.3 |
| `03_initial_config_export.sh` | 3.1 – 3.2 |
| `04_gitops_change_workflow.sh` | 4.1 – 4.4 (setup), run with `--merge` for 4.5 – 4.6 |
| `05_environment_promotion.sh` | 5.1 – 5.2 (setup), run with `--apply` for 5.3 – 5.5 |
| `06_rollback_demo.sh` | 6.1 – 6.4 |
| `run_all_tests.sh` | All tasks in sequence (pauses at PR approval steps) |

---

## 1. GitHub Repository Setup

- [x] 1.1 Designate a GitHub repository and directory path for Cribl configuration storage (e.g., `cribl-configs/`)
- [x] 1.2 Create `main` and `dev` branches in the repository
- [x] 1.3 Create a GitHub PAT or configure a GitHub App with read/write access to the config repository
- [x] 1.4 Configure branch protection on `main` to require at least one PR review before merge

## 2. Cribl Git Integration Configuration

- [x] 2.1 Navigate to Cribl Admin > Version Control > Remote and configure the GitHub repository URL
- [x] 2.2 Add the GitHub credentials (PAT or App token) to Cribl's Git integration settings
- [x] 2.3 Test the Git connection from the Cribl UI and confirm a successful connection

## 3. Initial Configuration Export

- [x] 3.1 Perform an initial commit of all current Cribl configuration to the `main` branch via the Cribl Git UI
- [x] 3.2 Verify the commit appears in the GitHub repository with all expected configuration files

## 4. Controlled Configuration Change via Git Workflow

- [x] 4.1 Create a feature branch from `dev` for a test configuration change (e.g., rename a pipeline)
- [x] 4.2 Apply the configuration change in the Cribl dev environment and commit it to the feature branch
- [x] 4.3 Raise a GitHub pull request from the feature branch to `main`
- [x] 4.4 Review and merge the pull request
- [x] 4.5 Apply the `main` branch configuration to the Cribl environment via the Cribl UI
- [x] 4.6 Verify the configuration change is live in the Cribl environment

## 5. Environment Promotion

- [x] 5.1 Confirm the validated dev configuration exists on the `dev` branch
- [x] 5.2 Raise a promotion pull request from `dev` to `main`
- [x] 5.3 Merge the promotion PR with reviewer approval
- [x] 5.4 Apply the `main` branch configuration to the production-equivalent Cribl environment
- [x] 5.5 Verify both environments are running identical configuration

## 6. Rollback Demonstration

- [x] 6.1 Identify the previous known-good commit SHA in the GitHub `main` branch history
- [x] 6.2 Apply the previous commit's configuration to the Cribl environment using the Cribl Git UI (switch to that commit)
- [x] 6.3 Verify the Cribl environment has reverted to the previous configuration
- [x] 6.4 Confirm the rollback is recorded in the Git history (as a revert commit or tag)
