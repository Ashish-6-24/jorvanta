<div align="center">

# Jorvanta

**A cloud-native banking web application with an on-cluster Ollama AI assistant, shipped via GitHub Actions DevSecOps and operated on Amazon EKS 1.36 with Terraform, Argo CD GitOps, Argo Rollouts, and LGTM observability.**

Active portfolio and reference architecture, maintained on Amazon EKS 1.36. Licensed under the [MIT License](LICENSE).

[![DevSecOps CI](https://github.com/Ashish-6-24/jorvanta/actions/workflows/devsecops.yml/badge.svg)](https://github.com/Ashish-6-24/jorvanta/actions/workflows/devsecops.yml)
[![Terraform Checks](https://github.com/Ashish-6-24/jorvanta/actions/workflows/terraform-ci.yml/badge.svg)](https://github.com/Ashish-6-24/jorvanta/actions/workflows/terraform-ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

</div>

<p align="center">
<img src="docs/screenshots/01-dashboard-ai-chatbot.png" alt="Jorvanta banking dashboard with on-cluster Ollama AI assistant running on Amazon EKS" width="900">
</p>

<div align="center">

| GitOps sync | Container CVEs | CI to digest bump | Availability SLO | Backend tests |
| --- | --- | --- | --- | --- |
| **18/18** Healthy | **0** fixable HIGH/CRIT | **2m 23s** (8 gates) | **99.50%** (100% left) | **62/62** JUnit/Spring |

</div>

## Run locally

Requires Docker Engine `>= 24.0` and Docker Compose v2 (Java 21 is optional outside Docker).

Clone the repository and start MySQL, Ollama, the model puller, and the Spring Boot backend:

```bash
git clone https://github.com/Ashish-6-24/jorvanta.git
cd jorvanta
cp .env.example .env
docker compose up -d --build
```

Verify readiness at `http://localhost:8080/actuator/health`, run backend tests, and run offline linting and IaC validation:

```bash
curl -fsS http://localhost:8080/actuator/health
(cd backend && ./mvnw -B verify)
docker compose config --quiet
helm lint --strict ./helm/jorvanta -f ./helm/jorvanta/values.yaml -f ./helm/jorvanta/values-eks.yaml
terraform -chdir=terraform fmt -check -recursive && terraform -chdir=terraform validate && terraform -chdir=terraform test
```

Stop containers while preserving volumes, or remove volumes for a clean reset:

```bash
docker compose down
docker compose down --volumes
```

## Architecture

<p align="center">
<img src="docs/architecture/jorvanta-architecture.png" alt="Jorvanta system architecture across four stages: Build and Ship CI/CD, Terraform and Argo CD platform on AWS VPC and EKS 1.36, EKS runtime with AWS NLB, Envoy Gateway, Argo Rollouts, Spring Boot 4.2, MySQL 8.4, Ollama, and External Secrets, and LGTM observability with OTel Collector, Grafana Alloy, Tempo, Loki, Prometheus, Sloth, and Grafana" width="960">
</p>

Every change flows through four isolated stages: GitHub Actions scans, builds, signs with keyless Cosign, and pins the `@sha256` digest into `helm/jorvanta/values-eks.yaml`; Terraform provisions a 3-AZ `10.0.0.0/16` VPC and Amazon EKS 1.36 Spot cluster where worker nodes carry no public IP addresses; Argo CD reconciles Envoy Gateway, Argo Rollouts, Spring Boot 4.2, MySQL 8.4 (with `VERIFY_CA` TLS), Ollama 0.5.7, Kyverno, and External Secrets Operator (via IAM Pod Identity); and the monitoring namespace collects metrics on `:8081`, pod logs via Grafana Alloy, and OTLP traces via OTel Collector into Prometheus, Sloth, Loki, Tempo, and Grafana.

## Live EKS verification

Every capture comes from live runs of the GitHub Actions DevSecOps pipeline and the Amazon EKS 1.36 cluster. Captured Dec 17, 2026 (CI run #22 at `81bad2f`).

<table>
<tr>
<td width="50%" valign="top">
<p><strong>Argo CD App-of-Apps (18/18 Healthy and Synced)</strong></p>
<img src="docs/screenshots/02-argocd.png" alt="Argo CD dashboard showing 18 Healthy and Synced applications on EKS" width="100%">
<p>Sync waves <code>-3</code> to <code>1</code> reconcile Envoy Gateway, cert-manager, ESO, Kyverno, Argo Rollouts, observability, and the Helm chart from Git.</p>
</td>
<td width="50%" valign="top">
<p><strong>GitHub Actions DevSecOps pipeline (2m 23s)</strong></p>
<img src="docs/screenshots/03-ci-pipeline.png" alt="GitHub Actions DevSecOps workflow passing all 8 jobs in 2 minutes 23 seconds" width="100%">
<p>Gitleaks, Spotless/Checkstyle, Semgrep, Maven/Sonar, <code>kubeconform</code>, Hadolint/Trivy, Docker Hub push, Cosign signing, and a <code>[skip ci]</code> digest bump.</p>
</td>
</tr>
<tr>
<td width="50%" valign="top">
<p><strong>Argo Rollouts canary AnalysisRun and weights</strong></p>
<img src="docs/screenshots/05-argo-rollout-canary.png" alt="Argo Rollouts backend rollout 2/2 available with Successful AnalysisRun and HTTPRoute traffic weights" width="100%">
<p><code>rollout.argoproj.io/backend</code> (<code>2/2</code> Available), <code>AnalysisRun</code> <code>Successful</code>, and Envoy Gateway weights at <code>100%</code> stable / <code>0%</code> canary.</p>
</td>
<td width="50%" valign="top">
<p><strong>Sloth SLO and error budget dashboard (99.50%)</strong></p>
<img src="docs/screenshots/08-grafana-sloth-slo-dashboard.png" alt="Grafana Sloth SLO dashboard showing 99.50 percent target and 100 percent error budget remaining" width="100%">
<p>Multi-window error ratios (5m, 30m, 1h, 6h) and burn rate tracking against the 99.50% availability target.</p>
</td>
</tr>
<tr>
<td width="50%" valign="top">
<p><strong>Loki live container logs via Grafana Alloy</strong></p>
<img src="docs/screenshots/06-grafana-loki-logs.png" alt="Grafana Explore showing Loki logs for namespace jorvanta" width="100%">
<p>Live container logs for <code>namespace=jorvanta</code>, including Ollama <code>/api/chat</code> and <code>/api/tags</code> latency entries.</p>
</td>
<td width="50%" valign="top">
<p><strong>Tempo distributed traces via OTel Collector</strong></p>
<img src="docs/screenshots/07-grafana-tempo-traces.png" alt="Grafana Explore showing Tempo traces for the jorvanta service" width="100%">
<p>End-to-end spans for <code>jorvanta</code> SQL queries and Flyway migrations (<code>1 ms</code> to <code>36 ms</code>) with <code>/actuator/*</code> probe noise filtered out.</p>
</td>
</tr>
</table>

## Operational stress and impact

| System owned | Failure mode | Engineering fix | Measurable impact |
| --- | --- | --- | --- |
| DevSecOps CI/CD (`devsecops.yml`) | Trivy blocked builds on 38 fixed HIGH/CRITICAL CVEs in Spring Boot 3.4.13; Maven Central returned HTTP `429` rate limits with poisoned `.lastUpdated` caches; an expired `GITOPS_PAT` returned `403` on manifest bumps. | Upgraded `backend/pom.xml` to Spring Boot 4.2.0 (`spring-boot-starter-flyway`), added `.lastUpdated` purge with 3-attempt retry backoff, and switched `bump.yml` to job-scoped `github.token`. | Reduced container findings to `0` fixable HIGH/CRITICAL CVEs (4 documented IaC exceptions in `.trivyignore`; `62` JUnit/Spring tests: 54 unit + 8 `@SpringBootTest`) and completed full push, digest scan, and `[skip ci]` bump in `2m 23s` (CI run #22). |
| GitOps bootstrap and ingress (Argo CD + Envoy Gateway) | `cert-manager` missed Gateway API solvers when booted before Envoy Gateway CRDs existed, and `GatewayClass` defaulted to AWS Classic LB without explicit NLB annotations. | Moved `envoy-gateway` to Sync Wave `-3` ahead of `cert-manager` in Wave `-2` and bound `GatewayClass` to an `EnvoyProxy` CRD with AWS NLB parameters. | Reached `18/18` `Synced` and `Healthy` Argo CD applications on clean bootstrap with deterministic NLB provisioning. |
| EKS observability (Grafana + OTel Collector) | Grafana failed startup because `jorvanta-monitoring-secret` lacked the `admin-user` key expected by `kube-prometheus-stack`, while 10-second `/actuator/*` probes flooded Tempo with noise spans. | Synced both `admin-user` and `grafana_password` via `external-secrets.io/v1` (ESO `2.8.0`) and added an OTTL `filter/healthchecks` processor in `otel-collector-values.yml`. | Eliminated Grafana secret crash loops and restricted Tempo traces to real banking and SQL spans (`1 ms` to `36 ms`). |

## Decisions and tradeoffs

| Decision | Chosen approach | Rejected alternative and reason |
| --- | --- | --- |
| Traffic splitting and ingress | Envoy Gateway (Kubernetes Gateway API) | Istio service mesh adds sidecar memory overhead across every pod for a three-service workload. |
| Log shipping | Grafana Alloy DaemonSet (`capabilities.drop: [ALL]`) | Promtail reached end of life in March 2026; Alloy provides native OTel/Loki pipelines with persistent node-local positions. |
| EKS API access | Operator `/32` CIDR allowlist (`admin_cidr`) on the EKS endpoint | Maintaining a dedicated Bastion host or VPN adds operational surface area for single-operator cluster administration. |
| GitOps manifest updates | Job-scoped `github.token` (`contents: write`) updating Git-synced Helm values | Long-lived personal access tokens (`GITOPS_PAT`) expire silently, and OCI Helm registries add unnecessary pull-secret plumbing. |
| Concurrency and LLM protection | Flyway `ddl-auto=validate`, ascending-ID `PESSIMISTIC_WRITE` locks, and in-process `ChatRateLimiter` (1 in-flight, 10/min) | Hibernate `ddl-auto=update` risks schema drift, and an external Redis rate limiter is unnecessary for a single-app backend. |

## Stack and platform layers

| Layer | Responsibility | Technologies and pinned versions | Location |
| --- | --- | --- | --- |
| Edge | Public entry, TLS, weighted routing | AWS NLB, Envoy Gateway `v1.2.4` (Gateway API), cert-manager `v1.21.1` | `gitops/gateway/`, `gitops/cert-manager/` |
| Application | Banking UI, auth, transfers, AI chat API | Spring Boot `4.2.0`, Java 21 (virtual threads), Thymeleaf, Spring Security, Flyway | `backend/` |
| Data and AI | Ledger persistence and on-cluster LLM | MySQL `8.4` StatefulSet (`gp3` EBS), Ollama `0.5.7` (`tinyllama`) | `helm/jorvanta/` |
| Platform and security | Admission control, secrets, progressive delivery | Argo Rollouts `2.44.0`, ESO `2.8.0` (`v1`), Kyverno `3.10.0`, AWS Secrets Manager | `gitops/argocd/platform/`, `k8s/policies/` |
| Observability | Metrics, logs, traces, and SLO burn rates | `kube-prometheus-stack` `96.2.1`, Sloth, Alloy `1.16.1`, Loki `22.0.1`, OTel `0.184.3`, Tempo `3.2.2` | `gitops/observability/` |
| Infrastructure | Multi-AZ networking, compute, and IAM | Terraform `>= 1.11.0` (native S3 locking), Amazon EKS `1.36` Spot, Pod Identity | `terraform/` |
| Delivery | Security scanning, signing, and reconciliation | GitHub Actions (SHA-pinned), Gitleaks, Semgrep, Trivy, Hadolint, Cosign, Argo CD `v3.6.6` (chart `10.18.2`) | `.github/workflows/`, `gitops/argocd/`, `scripts/` |

## Deploy to AWS EKS

> [!IMPORTANT]
> AWS EKS deployment requires Terraform `>= 1.11.0`, AWS CLI `>= 2.0` (SSO or EC2 instance profile), `kubectl >= 1.36`, `helm >= 3.14`, `jq`, `openssl`, and `git`, along with IAM permissions for EKS, VPC/EC2, IAM/Pod Identity, S3, Secrets Manager, and ELB.

1. Bootstrap the remote S3 state bucket once per AWS account and generate `terraform/backend.hcl`:

```bash
terraform -chdir=terraform/bootstrap init
terraform -chdir=terraform/bootstrap plan
terraform -chdir=terraform/bootstrap apply
terraform -chdir=terraform/bootstrap output -raw backend_hcl > terraform/backend.hcl
```

2. Configure `admin_cidr` (operator public IP `/32`) and optional `alert_email`, review the plan, and provision infrastructure:

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
terraform -chdir=terraform init -backend-config=backend.hcl
terraform -chdir=terraform plan
./scripts/deploy.sh --infra
```

3. Populate AWS Secrets Manager out of band, bind repository and Docker Hub references, push the commit, and reconcile Argo CD:

```bash
./scripts/set-secrets.sh --generate
./scripts/configure.sh --repo OWNER/jorvanta --dockerhub DOCKERHUB_USER --region us-east-1
git add -A && git commit -m "chore: configure deployment environment" && git push
./scripts/deploy.sh
```

4. Verify Argo CD sync status, workloads, and Grafana:

```bash
kubectl -n argocd get applications
kubectl -n jorvanta get rollout,pods,svc,gateway,httproute
kubectl -n monitoring port-forward svc/observability-grafana 3000:80
```

5. Tear down Argo CD applications, LoadBalancers, PVCs, and AWS infrastructure cleanly (pass `--bootstrap` to `./scripts/destroy.sh` to remove the state bucket as well):

```bash
./scripts/destroy.sh
```

## Known limits

- A single NAT Gateway is shared across three availability zones, creating a single-AZ egress failure domain that a high-availability deployment would replace with per-AZ NAT Gateways.
- MySQL runs as an in-cluster StatefulSet on an encrypted `gp3` volume; production financial workloads would move to Multi-AZ Amazon RDS with automated point-in-time recovery.
- TLS via cert-manager HTTP-01 is wired in GitOps manifests and disabled by default until a DNS hostname resolves to the Envoy NLB.
- Alertmanager is only enabled with email routing (`critical` and `warning` receivers); set `__SMTP_FROM_EMAIL__`, `__SMTP_USERNAME__`, `__ALERT_EMAIL__` in `gitops/observability/prometheus-values.yml` and populate AWS Secrets Manager `jorvanta/alertmanager` (`smtp_password`) before live delivery.

> [!NOTE]
> Full environment variable specs, AWS Secrets Manager schemas, and extended cluster options live in [docs/deployment.md](docs/deployment.md). Incident recovery, credential rotation, and stuck-finalizer procedures live in [docs/runbook.md](docs/runbook.md). Supply-chain controls and vulnerability reporting live in [SECURITY.md](SECURITY.md).
