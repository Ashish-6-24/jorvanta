# Running and Deployment Status

## Supported Local Run (Docker Compose)

Requirements: Docker Engine and the Docker Compose plugin.

```bash
cp .env.example .env
make up
```

Compose starts MySQL, Ollama, the Spring Boot application, and a one-shot task that pulls `OLLAMA_MODEL`. Flyway validates and migrates the MySQL schema automatically (`V1__create_accounts_and_transactions.sql` and `V2__index_transactions_by_account_and_time.sql`). Banking operations remain available even when Ollama is offline. Open <http://localhost:8080>; the health endpoint is <http://localhost:8080/actuator/health>.

To run tests, Spotless/Checkstyle verification, and JaCoCo coverage generation offline:

```bash
make test
```

## Offline Validation ($0)

Run local linters, unit tests, Helm strict checks, kubeconform `1.36.0` schema validation, Trivy security scans, and mocked Terraform tests offline before provisioning AWS:

```bash
make lint
make k8s-check
make tf-validate
```

## Ephemeral AWS EKS Proof Run (<$1, ~30 minutes)

If starting from a fresh Ubuntu EC2 control host, run [ansible/README.md](../ansible/README.md) (`ansible-playbook -i ansible/inventory.ini ansible/site.yml`) first to install AWS CLI v2, Terraform, `kubectl`, Helm, `gh`, configure AWS, and clone the repository.

`terraform/` provisions a complete multi-AZ AWS EKS `1.36` cluster using `terraform-aws-modules/vpc/aws`, `terraform-aws-modules/eks/aws`, and `terraform-aws-modules/eks-pod-identity/aws`, tuned for short proof runs (`SPOT` nodes, `single_nat_gateway = true`, `$0/mo` SSM Standard, and `$2` budget alert):

1. Bootstrap remote S3 state once (unique per AWS account, generates `terraform/backend.hcl`):
   ```bash
   terraform -chdir=terraform/bootstrap init
   terraform -chdir=terraform/bootstrap apply
   terraform -chdir=terraform/bootstrap output -raw backend_hcl > terraform/backend.hcl
   ```
2. Set `admin_cidr` (`<YOUR_PUBLIC_IP>/32`) and optional `alert_email` in [terraform/terraform.tfvars](../terraform/terraform.tfvars), then provision VPC, EKS, Managed Spot Node Group, Pod Identity associations (`ebs-csi`, `external-secrets`), `gp3` default `StorageClass`, Argo CD, and SSM parameters:
   ```bash
   ./scripts/deploy.sh --infra
   ```
3. Populate the `/jorvanta/*` SSM SecureString parameters out of band, configure placeholders (owner, AWS region, optional domain/email), commit & push, and reconcile Argo CD + Jorvanta:
   ```bash
   ./scripts/set-secrets.sh --generate
   ./scripts/configure.sh --repo OWNER/jorvanta --dockerhub <DOCKERHUB_USER> --region <AWS_REGION>
   git add -A && git commit -m "chore: configure environment" && git push
   ./scripts/deploy.sh
   ```
   - EKS Pod Identity injects temporary IAM credentials directly into the `external-secrets` ServiceAccount (no `hostNetwork: true` or IAM role assumption needed).
   - [helm/jorvanta/values-eks.yaml](../helm/jorvanta/values-eks.yaml) enables `hostUsers: false` for EKS `1.36` (`containerd 2.0+` and Linux `>= 6.3`; verify nodes with `kubectl get nodes -o wide`).
   - For HTTP-only testing on the NLB address without a domain, set `gateway.hostname: ""` and `gateway.tls.enabled: false` in `helm/jorvanta/values.yaml` (or use `k8s/gateway-http/` when applying standalone `gitops/argocd/jorvanta-raw.yml` without `platform/jorvanta.yml`; never apply both at once). For live HTTPS without purchasing a domain, resolve Envoy Gateway's NLB IP (`dig +short <NLB_DNS> | head -n1`) and set `__DOMAIN__` to `jorvanta.<LB_IP>.sslip.io` for Let's Encrypt HTTP-01 TLS.
4. Capture proof-of-work screenshots ([docs/proof-of-work](proof-of-work/README.md)), then **immediately** tear down all Argo CD apps, Gateways, LoadBalancers, PVCs, and AWS resources so no orphan NLB/EBS charges remain:
   ```bash
   make eks-destroy
   # or ./scripts/destroy.sh --bootstrap  # also deletes empty state bucket
   ```

Ollama model downloads use a one-shot Job with HTTPS egress; the long-running Ollama Deployment is limited to cluster DNS and has no external egress. For a later model change, first scale Ollama replicas to `0` so the Job and running server do not write concurrently to the same `ReadWriteOnce` PVC.

### Monitoring and admission

Argo CD installs `kube-prometheus-stack` (`Wave 0`, Alertmanager disabled) after External Secrets syncs `jorvanta-monitoring-secret` (`admin-user` + `grafana_password`) in `Wave -1`. A `ServiceMonitor` scrapes the backend management port `8081` (`10s` interval) so Argo Rollouts `AnalysisTemplate` evaluates `/api/test` 5xx rates per `backend-canary` service. OTel Collector drops noisy `/actuator/*` health/scrape spans before forwarding traces to Tempo, and the Grafana dashboard provides `$namespace` and `$service` template selectors.

Application container images are pinned by digest, including the backend image generated from its build. Kyverno CEL policies in `k8s/policies/` enforce non-root workloads, resource requests/memory limits, and `@sha256:` digest references. Pushes to `main` run all validation gates in `devsecops.yml`, build and push `sha-<7>` to Docker Hub (`docker_push.yml`), and commit the updated tag and digest directly to [values-eks.yaml](../helm/jorvanta/values-eks.yaml) and [backend_rollout.yml](../k8s/app/backend_rollout.yml) via `bump.yml` (`[skip ci]`).
### Rotate MySQL credentials

ESO refreshes the Kubernetes Secret periodically, but environment variables in running pods do not update and MySQL initialization scripts do not overwrite existing accounts inside initialized volumes. Update the DB user password directly in MySQL, update `/jorvanta/mysql/app-password` in SSM (`./scripts/set-secrets.sh --force`), wait for `ExternalSecret/mysql-credentials` to show `Ready`, then restart the `backend` Rollout (`kubectl -n jorvanta rollout restart rollout/backend`).
