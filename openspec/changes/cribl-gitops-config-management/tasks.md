## 1. GitHub Repository Setup

- [ ] 1.1 Designate a GitHub repository and directory path for Cribl configuration storage (e.g., `cribl-configs/`)
- [ ] 1.2 Create `main` and `dev` branches in the repository
- [ ] 1.3 Create a GitHub PAT or configure a GitHub App with read/write access to the config repository
- [ ] 1.4 Configure branch protection on `main` to require at least one PR review before merge

## 2. Cribl Git Integration Configuration

- [ ] 2.1 Navigate to Cribl Admin > Version Control > Remote and configure the GitHub repository URL
- [ ] 2.2 Add the GitHub credentials (PAT or App token) to Cribl's Git integration settings
- [ ] 2.3 Test the Git connection from the Cribl UI and confirm a successful connection

## 3. Initial Configuration Export

- [ ] 3.1 Perform an initial commit of all current Cribl configuration to the `main` branch via the Cribl Git UI
- [ ] 3.2 Verify the commit appears in the GitHub repository with all expected configuration files

## 4. Controlled Configuration Change via Git Workflow

- [ ] 4.1 Create a feature branch from `dev` for a test configuration change (e.g., rename a pipeline)
- [ ] 4.2 Apply the configuration change in the Cribl dev environment and commit it to the feature branch
- [ ] 4.3 Raise a GitHub pull request from the feature branch to `main`
- [ ] 4.4 Review and merge the pull request
- [ ] 4.5 Apply the `main` branch configuration to the Cribl environment via the Cribl UI
- [ ] 4.6 Verify the configuration change is live in the Cribl environment

## 5. Environment Promotion

- [ ] 5.1 Confirm the validated dev configuration exists on the `dev` branch
- [ ] 5.2 Raise a promotion pull request from `dev` to `main`
- [ ] 5.3 Merge the promotion PR with reviewer approval
- [ ] 5.4 Apply the `main` branch configuration to the production-equivalent Cribl environment
- [ ] 5.5 Verify both environments are running identical configuration

## 6. Rollback Demonstration

- [ ] 6.1 Identify the previous known-good commit SHA in the GitHub `main` branch history
- [ ] 6.2 Apply the previous commit's configuration to the Cribl environment using the Cribl Git UI (switch to that commit)
- [ ] 6.3 Verify the Cribl environment has reverted to the previous configuration
- [ ] 6.4 Confirm the rollback is recorded in the Git history (as a revert commit or tag)
