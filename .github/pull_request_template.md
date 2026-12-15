## Summary

<!-- Describe what this PR changes and why -->

## Checklist

- [ ] Local checks pass (`make lint` and `make test`)
- [ ] No secrets or hardcoded domains/credentials committed (`devsecops.yml` `secrets-scan` clean)
- [ ] Terraform formatted, validated & unit-tested (`make tf-validate` / `terraform-ci.yml`) if `terraform/` changed
- [ ] Kubernetes & Helm configs validated (`make k8s-check` / `helm-k8s-validate.yml`) if `helm/`, `k8s/`, or `gitops/` changed
- [ ] DevSecOps workflow checks (`devsecops.yml`) pass
- [ ] Docs / runbooks / `CHANGELOG.md` updated if operational behavior changed
