# Blameless Postmortem & Shift Handoff Template

> Complete within 48 hours of incident mitigation. Focus on system & process gaps, never individual blame.

## 1. Incident Metadata

- **Incident ID / Title:** `INC-YYYY-MM-DD-XXX — Short summary`
- **Severity:** `Sev-1 (Total outage) | Sev-2 (Degraded / SLO burn) | Sev-3 (Minor)`
- **Start Time (UTC):** `YYYY-MM-DD HH:MM`
- **Mitigated Time (UTC):** `YYYY-MM-DD HH:MM`
- **Duration:** `Xh Ym`
- **Incident Commander / Authors:** `@handle`

## 2. Customer Impact & SLO Burn

- **User-Facing Impact:** (e.g., `/dashboard` HTTP 5xx rate, login/CSRF errors, `/api/chat` timeouts, NLB unreachable)
- **Error Budget Consumed (`README.md`):** `% of monthly 0.5% error budget`
- **Detection Source:** (`PrometheusRule` Sloth alert / Grafana panel / Argo Rollouts abort / Synthetic smoke test / User report)

## 3. Root Cause & Five Whys

1. **Why?**
2. **Why?**
3. **Why?**
4. **Why?**
5. **Root systemic gap:**

## 4. Timeline (UTC)

| Time (UTC) | Event / Observation / Action |
| :--- | :--- |
| `HH:MM` | Initial trigger or deployment (`sha-...`) |
| `HH:MM` | Alert fired / Canary AnalysisTemplate failed |
| `HH:MM` | Triage & mitigation step taken (`helm rollback` / `rollout undo`) |
| `HH:MM` | Confirmed recovery (`HTTP 200`, `p95 < 500ms`, zero `5xx`) |

## 5. What Went Well / What Could Be Improved

- **Worked well:** (e.g., automated canary abort, read-only rootfs, Secrets Manager isolation)
- **Friction / Gaps:** (e.g., missing runbook step, alert noise, probe timeout too tight)

## 6. Corrective Action Items

| Type | Action | Owner | Due Date | Tracking Issue |
| :--- | :--- | :--- | :--- | :--- |
| Prevent | | `@owner` | `YYYY-MM-DD` | `#...` |
| Detect | | `@owner` | `YYYY-MM-DD` | `#...` |
| Mitigate | | `@owner` | `YYYY-MM-DD` | `#...` |

## 7. Mid-Incident / Shift Handoff Checklist

- [ ] Current cluster status verified (`kubectl -n argocd get applications`, `kubectl -n jorvanta get pods`)
- [ ] Active mitigation / rollback state documented (e.g., pinned digest / paused rollout)
- [ ] Next owner briefed on remaining AWS cost exposure (`NLB`, `EBS`, `EC2` Spot nodes -> run `./scripts/destroy.sh` when done)
