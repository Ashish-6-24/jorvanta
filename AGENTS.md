# Project Conventions & Pre-Commit Checks

## Linting

Run `make lint` before committing any change to verify all local gates:

| Tool / Check | Scope | Command |
| :--- | :--- | :--- |
| Maven Checkstyle + Tests | Backend (`Java 21`, `google_checks.xml`) | `cd backend && ./mvnw -B validate spotless:check checkstyle:check` / `clean verify` |
| Docker Compose | Local stack (`compose.yaml`) | `docker compose config --quiet` |
| Helm Lint | App chart (`helm/jorvanta`) | `helm lint --strict ./helm/jorvanta` |
| Terraform Fmt & Test | IaC (`terraform/` & `bootstrap/`) | `terraform fmt -check -recursive terraform && terraform -chdir=terraform test` |
| Shell Syntax / ShellCheck | Scripts (`scripts/`, `local/`) | `bash -n` on `scripts/*.sh` (and optional `local/*.sh`) (`shellcheck` when installed) |
| YAML Validation | GitOps, policies, workflows | Python `yaml.safe_load_all` / `yamllint` |

Optional local security/workflow linters (`actionlint`, `tflint`, `hadolint`, `trivy`, `gitleaks`, `kubeconform`) are run automatically by `make lint` when present in `PATH`.
