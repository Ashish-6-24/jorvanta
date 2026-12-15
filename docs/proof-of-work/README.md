# EKS Proof-of-Work Evidence

Capture these artifacts while the ephemeral Spot EKS cluster is running, then immediately run `make eks-destroy` (`./scripts/destroy.sh`) so no NLB or EBS volumes remain billing.

## GitHub Setup (Once Before Sprint)
1. Configure Docker Hub credentials in **Settings -> Secrets and variables -> Actions**:
   - **Variable (`DOCKERHUB_USERNAME`):** Your Docker Hub username (recommended as an Actions Variable so job outputs & summaries pass repo names unmasked cleanly; Secrets fallback is also supported).
   - **Secret (`DOCKERHUB_TOKEN`):** Docker Hub access token with Read & Write permissions.
   - Optional **Secret (`GITOPS_PAT`):** Only needed if `main` branch protection blocks `github-actions[bot]` `[skip ci]` manifest bumps from `bump.yml`.
2. Optional **Protect `main`** with PR required checks (`lint`, `sast`, `test-and-sonar`, `secrets-scan`, `k8s-validate`, `image-scan` from `devsecops.yml`) + `.github/CODEOWNERS`.
## Checklist

- [ ] **Screen recording / GIF (2–3 min):** GitHub push -> DevSecOps CI (`secrets-scan`, `lint`, `sast`, `test-and-sonar`, `k8s-validate`, `image-scan`, `docker-push` -> `bump-manifest` `[skip ci]`) -> -> Argo CD sync on EKS -> live Jorvanta banking login + AI chat -> Grafana metrics.
- [ ] **Drift Self-Healing Clip (15s):** With `selfHeal: true`, scale or patch manually (`kubectl -n jorvanta scale pdb ...` or `kubectl -n jorvanta patch svc backend-stable -p '{"spec":{"ports":[{"name":"http","port":8080,"targetPort":8080}]}}'` / `kubectl -n jorvanta scale deployment ollama --replicas=0`), capture `kubectl -n argocd get app jorvanta -w` flipping `OutOfSync -> Synced` within seconds and restoring desired state.
- [ ] **Automated Canary Rollback Clip (Prometheus + Argo Rollouts):**
  - Open & merge a PR changing `backend.simulateCanaryError: true` in `helm/jorvanta/values-eks.yaml` (or returning HTTP 500 on `/api/test`).
  - Watch `kubectl argo rollouts get rollout backend -n jorvanta --watch` and `kubectl -n jorvanta get httproute jorvanta-backend -o yaml` show Envoy `80/20` traffic split (`backend-stable: 80`, `backend-canary: 20`).
  - Send probe traffic to `/api/test` (`while true; do curl -s -o /dev/null -w '%{http_code}\n' "https://${DOMAIN}/api/test"; sleep 1; done`) until `AnalysisRun` detects 5xx error rate >= 5%, aborts the canary automatically, and reverts `HTTPRoute` to `100/0` on `backend-stable`.
- [ ] **`01-eks-cluster.png`:** `kubectl get nodes,pods,svc,rollout,gateway,httproute -A` showing EKS nodes and healthy pods.
- [ ] **`02-argocd-tree.png`:** Argo CD application tree (`Synced` / `Healthy`) across Waves `-3`..`1` (`namespaces`, `envoy-gateway`, `cert-manager`, `external-secrets`, `argo-rollouts`, `kyverno`, `observability`, and `jorvanta`).
- [ ] **`03-github-actions.png`:** Green DevSecOps pipeline + automated GitOps PR Policy Gate (`devsecops.yml`, `k8s_validate.yml`, `docker_push.yml`, `bump.yml`, `terraform-ci.yml`).
- [ ] **`04-grafana-and-eso.png`:** Grafana dashboard displaying live JVM/HTTP metrics + `kubectl -n jorvanta get externalsecret`.
- [ ] **`05-aws-zero-cleanup.png`:** Post-`make eks-destroy` check showing `0` Load Balancers, `0` unattached EBS volumes, and `0` NAT Gateways.
