# ArgoCD is installed inside the cluster by Terraform; platform and app manifests are synced via GitOps.
resource "helm_release" "argocd" {
  count = var.enable_argocd ? 1 : 0

  name       = "argocd"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  version    = var.argocd_chart_version

  namespace        = "argocd"
  create_namespace = true

  wait    = true
  timeout = 900

  values = [
    yamlencode({
      configs = {
        # Default admin / admin login for the demo cluster (bcrypt hash of "admin").
        secret = {
          argocdServerAdminPassword      = "$2a$10$REDACTED_PASSWORD_HASH"
          argocdServerAdminPasswordMtime = "2026-12-17T00:00:00Z"
        }
        params = {
          # plain HTTP behind kubectl port-forward
          "server.insecure" = true
        }
        repositories = {
          jorvanta = {
            url  = "https://github.com/Ashish-6-24/jorvanta.git"
            type = "git"
            name = "jorvanta"
          }
          envoyproxy-oci = {
            url       = "docker.io/envoyproxy"
            type      = "helm"
            name      = "envoyproxy-oci"
            enableOCI = "true"
          }
        }
        cm = {
          "resource.customizations.health.argoproj.io_Application" = <<-EOT
            hs = {}
            hs.status = "Progressing"
            hs.message = ""
            if obj.status ~= nil and obj.status.health ~= nil then
              hs.status = obj.status.health.status
              if obj.status.health.message ~= nil then
                hs.message = obj.status.health.message
              end
            end
            return hs
          EOT
        }
      }
      server = {
        service = {
          type = "ClusterIP"
        }
      }
      # not used here, saves memory on ephemeral nodes
      dex           = { enabled = false }
      notifications = { enabled = false }
    })
  ]

  depends_on = [module.eks]
}
