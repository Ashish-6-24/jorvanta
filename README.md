# Jorvanta

Jorvanta is a server-rendered banking application built with Java 21, Spring Boot 3.4.13, and Flyway. It uses Thymeleaf for its web pages, MySQL 8.4 for persistent data with pessimistic row locking, Spring Security for authentication, and Ollama (`tinyllama`) with per-user rate limiting for optional local AI chat.

The application source, Maven build (Spotless, Checkstyle, JaCoCo), multi-arch Buildx Bake target, and container definition live in `backend/`. The repository tracks **Docker Compose** (`compose.yaml`) for local development and **AWS EKS + Argo CD** (`helm/jorvanta/`, `k8s/`, `gitops/`, `terraform/`, `ansible/`) for cloud deployment.

## Architecture & Proof of Work

```mermaid
flowchart LR
  Dev["GitHub Push"] --> CI["GitHub Actions<br/>Secrets + Lint + Semgrep + Verify + Hadolint/Trivy + Kubeconform"]
  CI -->|"sha-<7>@sha256:..."| DH["Docker Hub (Digest Pinned)"]
  Dev --> Argo["Argo CD (EKS 1.36)"]
  Argo -->|helm/jorvanta + values-eks.yaml| EKS["EKS Spot Nodes<br/>Envoy NLB Gateway -> Spring Boot -> MySQL / Ollama"]
  SSM["AWS SSM + Pod Identity"] -->|ExternalSecret| EKS
  EKS -->|"Metrics · Alloy Logs · OTel Traces"| Obs["Prometheus · Grafana · Loki · Tempo · Sloth SLOs"]
```

- **Local Inner Loop (`compose.yaml`):** Browser -> Spring Boot 3.4.13 (`:8080`, Thymeleaf + Spring Security + Flyway `V1`/`V2`) -> MySQL 8.4 + Ollama (`tinyllama`).
- **Cloud Topology (`terraform/` + `gitops/`):** Multi-AZ VPC (`single_nat_gateway = true`), EKS `1.36` Spot nodes, Envoy Gateway NLB + `BackendTrafficPolicy` session affinity, Argo Rollouts canary (`backend-stable` / `backend-canary`), Kyverno `policies.kyverno.io/v1` admission policies (`k8s/policies/`), and 3-signal observability (`Prometheus`, `Grafana`, `Loki`, `Tempo`, `Grafana Alloy`, `OTel Collector` dropping `/actuator/*` spans, Sloth MWMB SLO rules).
- **Proof of work:** Live EKS screenshots and recording notes are archived in [docs/proof-of-work](docs/proof-of-work/README.md) so the ephemeral EKS cluster can be destroyed immediately after verification.

## One-Command Quickstart

### Local Docker Compose

```bash
cp .env.example .env
make up            # App (:8080), MySQL (Flyway V1/V2), Ollama + model pull
make test          # Isolated H2 unit/integration tests + Flyway validate + Checkstyle + JaCoCo
make lint          # All local linters (Maven Checkstyle, Compose, Helm strict, Terraform, Bash)
make generate-slos # Regenerate PrometheusRule MWMB SLOs from gitops/observability/slos/jorvanta-slo-spec.yaml
make logs          # Tail logs
make down          # Stop stack (add `docker compose down --volumes` to reset DB/models)
```

### Offline Validation & Ephemeral AWS EKS Proof Run

All Helm charts and Kubernetes policies are validated offline (`helm lint --strict`, `kubeconform -kubernetes-version 1.36.0`, Kyverno CEL policies, Trivy, and mocked `terraform test`) before provisioning AWS:

```bash
# Offline EKS validation ($0)
make k8s-check
make tf-validate

# Ephemeral Spot EKS deployment (30-min proof run -> immediate teardown)
./scripts/deploy.sh --infra
./scripts/set-secrets.sh --generate
./scripts/configure.sh --repo OWNER/jorvanta --dockerhub <DOCKERHUB_USER> --region <AWS_REGION>
./scripts/deploy.sh
make eks-destroy
```

## Configuration

Copy `.env.example` to `.env` for local Compose (`.env` is git-ignored). For EKS/GitOps, run `./scripts/configure.sh` with `--repo`, `--dockerhub`, `--branch`, `--region`, `--domain`, and `--email` (or interactively with no flags).

| Variable | Purpose | Default |
| --- | --- | --- |
| `MYSQL_HOST` | MySQL hostname | `localhost` (Maven) / `mysql` (Compose & Helm) |
| `MYSQL_PORT` | MySQL port | `3306` |
| `MYSQL_DATABASE` | Database name | `jorvanta` |
| `MYSQL_USER` | Database user | `jorvanta` |
| `MYSQL_PASSWORD` | Database password | Set in `.env` (Compose) / SSM + ExternalSecret (EKS) |
| `MYSQL_ROOT_PASSWORD` | MySQL root password | Set in `.env` (Compose) / SSM + ExternalSecret (EKS) |
| `OLLAMA_URL` | Ollama HTTP endpoint | `http://localhost:11434` (Maven) / `http://ollama:11434` |
| `OLLAMA_MODEL` | Ollama chat model | `tinyllama` |
| `APP_PORT` | Host port for Compose app | `8080` |

## Service Level Objectives (SLOs)

- **Availability SLO:** **99.5%** of non-4xx HTTP requests (`status !~ "4.."`, excluding `/api/test` canary drills and `/actuator/*` probes) succeed (`status !~ "5.."`) over a rolling 30-day window.
- **Latency SLO:** **95%** of non-chat API requests (`uri !~ "/api/chat|/actuator.*"`) complete within **500 ms** (`p95 < 500ms`); Ollama chat completions target `p95 < 15s` on CPU inference.
- **Error Budget & Low-Traffic Guard:** `0.5%` (~3.6 hours/month). Sloth CLI (`gitops/observability/slos/jorvanta-slo-spec.yaml` -> `make generate-slos`) generates Google SRE multi-window, multi-burn-rate recording rules and alerts in `gitops/observability/manifests/prometheusrule-jorvanta-slo.yaml`, gated by a `> 0.1 req/s` minimum traffic floor so low-traffic local blips do not distort ratios.

## Engineering Decisions & Tradeoffs

- **Helm primary (`helm/jorvanta/`) + plain K8s manifests (`k8s/app/`, `k8s/gateway-http/`, `k8s/gateway-https/`) (never deployed simultaneously):** Package and deploy consistently with `helm/jorvanta/` across Kind (`local/`) and EKS Argo CD Waves `-3` through `1`, while preserving plain raw Kubernetes YAML (`k8s/` + standalone `gitops/argocd/jorvanta-raw.yml`) selectively for Stage 1 learning and debugging alongside Kyverno CEL policies (`k8s/policies/`).
- **Schema-first Flyway (`V1`/`V2`) + Hibernate `validate`:** Prevents silent schema drift between MySQL and JPA entities, verified in isolated H2 unit/integration tests and paginated `/transactions` history.
- **Docker Hub public registry instead of ECR:** Zero AWS registry storage/data fees for portfolio proof runs, with immutable `sha-<7>@sha256:...` digest bumps automated on `main` (`docker_push.yml` -> `bump.yml`).
- **AWS SSM Parameter Store (`Standard`) + Pod Identity instead of Secrets Manager:** `$0.00/mo` (vs `$0.40/secret/mo`) with External Secrets Operator (`v1`) sync.
- **CPU-only quantized Ollama (`tinyllama`):** Keeps AI inference strictly `$0` without GPU instances (`~$0.53/hr`) or AWS GPU vCPU quota requests.
- **Ephemeral Spot EKS (`terraform/`):** Avoids always-on EKS charges (`~$73/mo` control plane + `~$32/mo` NAT + `~$16/mo` NLB) via offline pre-flight checks + short proof runs + `make eks-destroy`.

## FinOps Cost Breakdown

| Component | Local (`Compose`) | Ephemeral AWS EKS (`terraform/`) | Estimated 30-min EKS Run |
| --- | --- | --- | --- |
| Kubernetes Control Plane | — | Managed EKS (`1.36`) | **~$0.05–$0.08** (`$0.10/hr`) |
| Networking | Localhost | Multi-AZ VPC + `single_nat_gateway = true` + NLB | **~$0.24** (`$0.045/hr` NAT + pulls + NLB) |
| Compute (EC2) | Local CPU/RAM | `2x t3a.large` `SPOT` nodes | **~$0.03** (`~$0.025/hr x 2`) |
| Secrets | `.env` (git-ignored) | AWS SSM Parameter Store `Standard` + Pod Identity | **$0.00** |
| Encryption & Storage | Local Docker volumes | KMS-encrypted EKS secrets + `gp3` EBS + `AES256` S3 | **~$0.01** |
| **Total** | **$0.00 forever** | **Destroyed immediately via `make eks-destroy`** | **~$0.37 (under $1.00)** |

Guarded by a **$2/mo AWS Budget** email alert (`terraform/secrets.tf`).

## Troubleshooting Notes ("What Broke & How It Was Fixed")

1. **MySQL init failing on fresh EBS `gp3` (`ext4`) volumes:** `ext4` creates a root `lost+found` directory that aborts `mysqld --initialize`. Fixed by mounting the PVC with `subPath: mysql` in `helm/jorvanta/templates/mysql.yml`.
2. **In-memory Spring Security login/CSRF breaking across multiple pods:** Envoy Gateway routes directly to Pod IPs and ignores `Service` `sessionAffinity`. Fixed with a cookie-based `BackendTrafficPolicy` (`JORVANTA_AFFINITY`) on the `HTTPRoute` in `helm/jorvanta/templates/gateway.yml`.

See [deployment notes](docs/deployment.md), [runbook](docs/runbook.md), and [postmortem template](docs/postmortem-template.md).
