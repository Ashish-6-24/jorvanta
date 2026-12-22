# Operational Runbook (Local Compose & AWS EKS)

## 1. Local Docker Compose Operations

### Application does not start
1. Check service state: `docker compose ps`
2. Tail logs: `docker compose logs --tail=100 backend mysql ollama ollama-model`
3. Verify MySQL readiness: `docker compose ps mysql` (Wait until `(healthy)` before checking backend).
4. Verify Ollama model pull: if `ollama-model` failed, inspect `docker compose logs ollama-model` and `OLLAMA_MODEL` in `.env`. Banking features stay online if Ollama is down.

### Health check & schema validation
- Local readiness probe: <http://localhost:8080/actuator/health>
- Flyway manages `V1` (`accounts`, `transactions`) and `V2` (composite index on `(account_id, created_at)`). Hibernate runs with `ddl-auto=${DDL_AUTO:validate}`.

### Reset local data
`docker compose down` preserves volumes. To wipe local MySQL and Ollama volumes:
```bash
docker compose down --volumes
```

---

## 2. AWS EKS & GitOps Triage

### Check cluster & Argo CD sync status
```bash
kubectl get nodes -o wide
kubectl -n argocd get applications
kubectl -n jorvanta get rollout,pods,svc,pvc,gateway,httproute
```

### Grafana login fails or pod CrashLoops on secret
Verify `ExternalSecret/jorvanta-monitoring-secret` in `monitoring` is `SecretSynced` and contains both `admin-user` (`admin`) and `grafana_password`:
```bash
kubectl -n monitoring get externalsecret jorvanta-monitoring-secret
kubectl -n monitoring get secret jorvanta-monitoring-secret -o jsonpath='{.data}'
```

### Envoy Gateway has no NLB address
Inspect `GatewayClass/envoy-gateway` (`parametersRef` -> `EnvoyProxy/jorvanta-proxy`) and controller logs:
```bash
kubectl get gatewayclass envoy-gateway -o yaml
kubectl -n envoy-gateway-system get envoyproxy,svc,pods
kubectl -n envoy-gateway-system logs deploy/envoy-gateway --tail=50
```

### Canary rollout aborted or degraded
Argo Rollouts evaluates `AnalysisTemplate/backend-error-rate` on `backend-canary`. Inspect:
```bash
kubectl argo rollouts get rollout backend -n jorvanta || kubectl -n jorvanta describe rollout backend
kubectl -n jorvanta logs -l app.kubernetes.io/name=backend --tail=100
```

### Rotating MySQL credentials
See [deployment.md](./deployment.md#rotate-mysql-credentials).

### Incident Postmortem & Handoff
After any Sev-1/Sev-2 outage, aborted production canary, or cost/finops breach, record a blameless review using [postmortem-template.md](./postmortem-template.md).
