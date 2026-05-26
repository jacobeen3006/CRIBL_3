# Cribl GitOps Testing Scripts

These scripts automate all testing tasks defined in the GitOps configuration management change. They are designed to be run **from a remote workstation** that has network access to both Cribl and GitHub — not from a local development machine.

## Prerequisites

Install the following tools on the target workstation:

| Tool | Purpose | Install |
|------|---------|---------|
| `bash` ≥ 4.0 | Script runtime | Pre-installed on Linux/macOS; use Git Bash or WSL on Windows |
| `curl` | HTTP requests to Cribl and GitHub APIs | `apt install curl` / `brew install curl` |
| `jq` | JSON parsing | `apt install jq` / `brew install jq` |
| `git` | Git operations (required by 04/05 scripts for context only) | `apt install git` / `brew install git` |

## Setup

1. **Copy the repository to the target workstation.**

2. **Create `config.env` from the template:**
   ```bash
   cp scripts/gitops/config.env.example scripts/gitops/config.env
   ```

3. **Edit `config.env`** and fill in all values:
   - `CRIBL_DEV_URL` / `CRIBL_PROD_URL` — Base URLs of your Cribl Stream instances (e.g. `https://cribl.example.com:9000`)
   - `CRIBL_DEV_CLIENT_ID` / `CRIBL_DEV_CLIENT_SECRET` — OAuth2 client credentials from Cribl Admin > API Keys
   - `CRIBL_PROD_CLIENT_ID` / `CRIBL_PROD_CLIENT_SECRET` — Production Cribl credentials
   - `CRIBL_DEV_GROUP` / `CRIBL_PROD_GROUP` — Worker group name (use `default` for single-instance)
   - `GITHUB_TOKEN` — GitHub PAT with `repo` scope (classic) or Contents read/write + Pull requests (fine-grained)
   - `GITHUB_OWNER` — GitHub organisation or username
   - `GITHUB_REPO` — Config repository name (must exist before running)
   - `GITHUB_CONFIG_PATH` — Subdirectory for Cribl configs (e.g. `cribl-configs`)
   - `TEST_PIPELINE_ID` — ID of an existing pipeline to use for change/validation tests

4. **Make scripts executable:**
   ```bash
   chmod +x scripts/gitops/*.sh
   ```

5. **Run the preflight check:**
   ```bash
   bash scripts/gitops/00_preflight_check.sh
   ```
   All checks must pass before proceeding.

## Running the Tests

### Option A — Run all tests interactively (recommended)
```bash
bash scripts/gitops/run_all_tests.sh
```
The master script pauses at human-review steps (PR approvals) and resumes when you press ENTER.

### Option B — Dry run (validate prerequisites only, no changes)
```bash
bash scripts/gitops/run_all_tests.sh --dry-run
```

### Option C — Run individual scripts
Each script is self-contained and can be run independently:

| Script | Tasks | Description |
|--------|-------|-------------|
| `00_preflight_check.sh` | — | Verify tools, env vars, and connectivity |
| `01_github_repo_setup.sh` | 1.1–1.4 | Verify/create GitHub repo branches and protection |
| `02_cribl_git_config.sh` | 2.1–2.3 | Configure Cribl Git integration |
| `03_initial_config_export.sh` | 3.1–3.2 | Export initial Cribl config to GitHub |
| `04_gitops_change_workflow.sh` | 4.1–4.4 | Create feature branch, apply change, raise PR |
| `04_gitops_change_workflow.sh --merge` | 4.5–4.6 | Merge approved PR and verify change is live |
| `05_environment_promotion.sh` | 5.1–5.2 | Confirm dev config, raise promotion PR |
| `05_environment_promotion.sh --apply` | 5.3–5.5 | Merge promotion PR, apply to prod, verify |
| `06_rollback_demo.sh` | 6.1–6.4 | Identify previous commit and demonstrate rollback |

## PR Approval Workflow

Tasks 4.4 and 5.3 require a human reviewer to approve a GitHub pull request before the script can continue. The scripts print the PR URL and wait for ENTER:

```
  ACTION REQUIRED:
  A human reviewer must approve PR #42 at:
  https://github.com/your-org/cribl-configs/pull/42

  Once the PR is approved, re-run this script with:
    bash scripts/gitops/04_gitops_change_workflow.sh --merge
```

## Security Notes

- `config.env` contains credentials and **must not be committed to Git**. It is listed in `.gitignore`.
- Credentials are read from environment variables and never printed to stdout.
- The GitHub PAT requires only the minimum necessary scope (`repo` for classic PATs).
- Cribl API tokens are short-lived — re-authentication occurs automatically per script.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---------|-------------|-----|
| `[FAIL] curl is NOT installed` | curl missing | `apt install curl` |
| `HTTP 401` from Cribl | Wrong credentials | Check `CRIBL_DEV_CLIENT_ID` and secret |
| `HTTP 000` from Cribl | Network unreachable | Check Cribl URL and firewall rules (port 9000) |
| `HTTP 404` from GitHub | Wrong repo name | Check `GITHUB_OWNER` and `GITHUB_REPO` |
| `PR merge failed` | PR not approved | Have a reviewer approve the PR first |
| `Cribl git switch` fails | Git not configured | Run `02_cribl_git_config.sh` first |
