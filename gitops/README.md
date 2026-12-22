# Jorvanta GitOps

Declarative platform, 3-signal observability, and application delivery for AWS EKS (`1.36` Spot, `<$1` ephemeral budget) reconciled by **Argo CD** (installed by `terraform/argocd.tf`).

## Layout

```
gitops/
├── argocd/
│   ├── platform.yml           # App-of-apps entrypoint -> watches gitops/argocd/platform/
│   ├── jorvanta-raw.yml       # Optional standalone alternative using plain k8s/ (never apply alongside platform/jorvanta.yml)
│   └── platform/              # One Argo CD Application per platform/app component
├── namespaces/                # PSA labels (restricted on jorvanta, privileged on monitoring)
├── gateway/                   # EnvoyProxy AWS NLB config + GatewayClass (envoy-gateway)
├── cert-manager/              # Let's Encrypt staging + prod ClusterIssuers (Gateway API HTTP-01)
├── external-secrets/          # AWS Secrets Manager ClusterSecretStore + all ExternalSecrets
└── observability/             # Prometheus/Grafana, Loki, Tempo, Grafana Alloy, OTel Collector + rules
```

## Sync-Wave Order

1. **Wave `-3`** — `namespaces` (PSA `restricted` on `jorvanta`, `privileged` on `monitoring`), `envoy-gateway` (registers Gateway API & EnvoyProxy CRDs before `cert-manager` boots).
2. **Wave `-2`** — `cert-manager` (`v1.21.1`), `external-secrets` (`2.8.0` / `external-secrets.io/v1`), `kyverno` (`3.10.0`), `argo-rollouts` (`2.44.0` + `gatewayAPI` plugin).
3. **Wave `-1`** — `cert-manager-config`, `external-secrets-config` (`ClusterSecretStore`, `monitoring-externalsecret` with `admin-user` + `grafana_password`, `alertmanager-externalsecret` with `smtp_password`), `gateway-config` (`EnvoyProxy` NLB + `GatewayClass`), `policies` (`k8s/policies`).
4. **Wave `0`** — `observability` (`kube-prometheus-stack` `96.2.1`, Alertmanager enabled with email routing), `observability-loki` (`22.0.1`), `observability-tempo` (`3.2.2`), `jorvanta` (Git-synced Helm chart `helm/jorvanta/` + `values-eks.yaml`).
5. **Wave `1`** — `observability-alloy` (`1.16.1`, DaemonSet log shipping), `observability-otel-collector` (`0.184.3`, drops `/actuator/*` noise spans before forwarding to Tempo), `observability-config` (`prometheusrule-jorvanta.yml`, `servicemonitors.yml`, `dashboard-configmap.yml` with `$namespace`/`$service` template vars).

## Quick Usage

```bash
# 1. Populate Secrets Manager secrets & configure repo/region/domain/email
./scripts/set-secrets.sh --generate
./scripts/configure.sh --repo OWNER/jorvanta --dockerhub <DOCKERHUB_USER> --region <AWS_REGION>

# 2. Validate preflight & apply Argo CD app-of-apps
./scripts/deploy.sh

# 3. Open Grafana (admin / grafana_password from jorvanta/monitoring)
kubectl -n monitoring port-forward svc/observability-grafana 3000:80
```
