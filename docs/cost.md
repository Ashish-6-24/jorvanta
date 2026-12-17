# Cost & FinOps Breakdown (95% `kind` + 5% Ephemeral EKS)

| Component | Local (`Compose` / `kind`) | Ephemeral AWS EKS (`terraform/`) | Estimated 30–45 min EKS Run |
|---|---|---|---|
| Kubernetes Control Plane | `kind` (Docker) | Managed EKS (`1.36`) | **~$0.08** (`$0.10/hr`) |
| Networking | Localhost / `extraPortMappings` | Multi-AZ VPC + `single_nat_gateway = true` + NLB | **~$0.24** (`$0.045/hr` NAT + pulls + NLB) |
| Compute (EC2) | Local CPU/RAM | `2× t3a.large` `SPOT` nodes | **~$0.03** (`~$0.025/hr × 2`) |
| Secrets | Dev `Secret` (`mysql-secret.yml`) | AWS SSM Parameter Store `Standard` + Pod Identity | **$0.00** |
| Encryption & Storage | Local storage | KMS-encrypted EKS secrets (module-managed) + `gp3` EBS + `AES256` S3 | **~$0.02** |
| **Total** | **$0.00 forever** | **Destroyed immediately via `make eks-destroy`** | **~$0.37 (under $1.00)** |

- **Guardrail:** `terraform/budget.tf` configures a **$2 monthly AWS Budget** email alert (`monthly_budget_usd = 2`) when `alert_email` is set.
- **Local Modes:** `make up` (Docker Compose) and `make kind-up` (multi-node `kind` Kubernetes) run at **$0.00/mo** forever.
