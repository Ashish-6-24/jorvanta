.PHONY: help lint up down logs test k8s-check tf-validate generate-slos eks-destroy

help:
	@echo "Jorvanta Docker Compose, validation, and Terraform targets"
	@echo "  make lint          Run local linters and syntax checks across backend, Helm, Terraform, Compose, and scripts"
	@echo "  make up            Start app, MySQL, Ollama, and model via Docker Compose"
	@echo "  make down          Stop local Compose stack"
	@echo "  make logs          Tail local Compose logs"
	@echo "  make test          Run backend Maven verify (unit/integration tests, Checkstyle, JaCoCo)"
	@echo "  make k8s-check     Offline Helm lint, kubeconform (1.36.0), and Trivy checks for EKS"
	@echo "  make tf-validate   Format-check, validate, and unit-test Terraform stacks"
	@echo "  make eks-destroy   Safely delete Helm/ArgoCD/LoadBalancers/PVCs then terraform destroy"
	@echo "  make generate-slos Generate MWMB PrometheusRule YAML from Sloth SLO spec"

lint: tf-validate
	cd backend && ./mvnw -B validate checkstyle:check
	docker compose config --quiet
	helm lint --strict ./helm/jorvanta
	helm lint --strict ./helm/jorvanta -f ./helm/jorvanta/values.yaml -f ./helm/jorvanta/values-eks.yaml
	bash -n scripts/*.sh local/*.sh
	@command -v shellcheck >/dev/null 2>&1 && shellcheck -x scripts/*.sh local/*.sh || echo "shellcheck not installed; bash -n passed"
	@command -v yamllint >/dev/null 2>&1 && yamllint -c .yamllint.yml . || python3 -c "import glob, sys, yaml; [list(yaml.safe_load_all(open(f))) for pat in sys.argv[1:] for f in glob.glob(pat, recursive=True)]" ".github/workflows/*.yml" "gitops/**/*.yml" "k8s/**/*.yml" "compose.yaml" ".github/dependabot.yml" "ansible/*.yml" "ansible/group_vars/*.yml"
	@command -v actionlint >/dev/null 2>&1 && actionlint || echo "actionlint not installed (skipping workflow lint)"
	@command -v hadolint >/dev/null 2>&1 && hadolint backend/Dockerfile || echo "hadolint not installed (skipping Dockerfile lint)"

up:
	docker compose up -d --build

down:
	docker compose down

logs:
	docker compose logs -f

test:
	cd backend && ./mvnw -B clean verify

k8s-check:
	helm lint --strict ./helm/jorvanta
	helm lint --strict ./helm/jorvanta -f ./helm/jorvanta/values.yaml -f ./helm/jorvanta/values-eks.yaml
	@if command -v kubeconform >/dev/null 2>&1; then \
		helm template jorvanta ./helm/jorvanta -n jorvanta \
			| kubeconform -kubernetes-version 1.36.0 -strict -ignore-missing-schemas -summary; \
		helm template jorvanta ./helm/jorvanta -n jorvanta -f ./helm/jorvanta/values.yaml -f ./helm/jorvanta/values-eks.yaml \
			| kubeconform -kubernetes-version 1.36.0 -strict -ignore-missing-schemas -summary; \
		kubeconform -kubernetes-version 1.36.0 -strict -ignore-missing-schemas -summary \
			k8s/app k8s/gateway-http k8s/gateway-https k8s/policies \
			gitops/namespaces gitops/argocd/platform.yml gitops/argocd/jorvanta-raw.yml gitops/argocd/platform \
			gitops/cert-manager gitops/external-secrets gitops/gateway \
			gitops/observability/manifests; \
	else \
		echo "kubeconform not installed (skipping schema check); install with: brew install kubeconform"; \
	fi
	@if command -v trivy >/dev/null 2>&1; then \
		trivy config --severity CRITICAL,HIGH --exit-code 1 --ignorefile .trivyignore --helm-values ./helm/jorvanta/values-eks.yaml ./helm/jorvanta; \
		trivy config --severity CRITICAL,HIGH --exit-code 1 --ignorefile .trivyignore ./k8s; \
	else \
		echo "trivy not installed (skipping config scan); install with: brew install trivy"; \
	fi

tf-validate:
	terraform fmt -check -recursive terraform
	terraform -chdir=terraform init -backend=false -input=false >/dev/null
	terraform -chdir=terraform validate
	terraform -chdir=terraform test
	terraform -chdir=terraform/bootstrap init -backend=false -input=false >/dev/null
	terraform -chdir=terraform/bootstrap validate

eks-destroy:
	./scripts/destroy.sh

SLOTH_IMAGE ?= ghcr.io/slok/sloth@sha256:3a40c43f585a810badfb6ba5cf6165b84504f98a1e39e8715ad21991ab4e2902
generate-slos:
	@if command -v sloth >/dev/null 2>&1; then sloth generate -i gitops/observability/slos/jorvanta-slo-spec.yaml -o gitops/observability/manifests/prometheusrule-jorvanta-slo.yaml; else docker run --rm -v $(CURDIR):/work -w /work $(SLOTH_IMAGE) generate -i gitops/observability/slos/jorvanta-slo-spec.yaml > gitops/observability/manifests/prometheusrule-jorvanta-slo.yaml.tmp && mv gitops/observability/manifests/prometheusrule-jorvanta-slo.yaml.tmp gitops/observability/manifests/prometheusrule-jorvanta-slo.yaml; fi
