# Security Policy

## Reporting a Vulnerability
Please do not open public GitHub issues for security vulnerabilities. Report vulnerabilities privately to the repository maintainer with steps to reproduce.

## Security Controls Built Into Jorvanta
- **Zero static secrets in Git:** Secrets are read from environment variables locally and synced from AWS Secrets Manager via External Secrets Operator in-cluster.
- **Automated scanning:** Gitleaks (`secrets_scan.yml`), Semgrep (`sast.yml`), Hadolint & Trivy (`image_scan.yml`, `k8s_validate.yml`, `terraform-ci.yml`), `tflint`, Spotless/Checkstyle (`lint.yml`), and Dependabot.
- **Supply-chain integrity:** Container images built on `main`, published to Docker Hub as immutable `sha-<7>` tags with BuildKit provenance/SBOM, and digest-pinned in `helm/jorvanta/values-eks.yaml` & `k8s/app/backend_rollout.yml`.
- **Kyverno admission policies (`k8s/policies/`):**
  - **Enforced (`Deny` in namespace `jorvanta`):** digest-pinned images (`require-image-digest.yml`), resource requests and memory limits (`require-limits.yml`), and non-root execution (`require-non-root.yml`).
  - **Audited (`Audit`, `failurePolicy: Ignore`):** Cosign keyless signature verification (`verify-jorvanta-image.yml`), kept in audit mode to avoid admission webhook outages on ephemeral clusters and planned for promotion to `Deny`.
- **Runtime hardening:** Non-root containers, resource requests/limits, Kubernetes Pod Security Standards (`restricted`), and least-privilege `NetworkPolicy` isolation.
