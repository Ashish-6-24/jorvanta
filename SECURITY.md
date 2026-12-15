# Security Policy

## Reporting a Vulnerability
Please do not open public GitHub issues for security vulnerabilities. Report vulnerabilities privately to the repository maintainer with steps to reproduce.

## Security Controls Built Into Jorvanta
- **Zero static secrets in Git:** Secrets are read from environment variables locally and synced from AWS SSM Parameter Store via External Secrets Operator in-cluster.
- **Automated scanning:** Gitleaks (`secrets_scan.yml`), Semgrep (`sast.yml`), Hadolint & Trivy (`image_scan.yml`, `k8s_validate.yml`, `terraform-ci.yml`), `tflint`, Spotless/Checkstyle (`lint.yml`), and Dependabot.
- **Supply-chain integrity:** Container images built on `main`, published to Docker Hub as immutable `sha-<7>` tags with BuildKit provenance/SBOM, digest-pinned in `helm/jorvanta/values-eks.yaml` & `k8s/app/backend_rollout.yml`, and enforced at admission time by Kyverno.
- **Runtime hardening:** Non-root containers, resource requests/limits, Kubernetes Pod Security Standards (`restricted`), and least-privilege `NetworkPolicy` isolation.
