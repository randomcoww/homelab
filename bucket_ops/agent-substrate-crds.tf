resource "minio_s3_object" "fluxcd-agent-substrate-crds" {
  for_each = {
    "manifest.yaml" = join("\n---\n", [
      for _, m in [
        {
          apiVersion = "helm.toolkit.fluxcd.io/v2"
          kind       = "HelmRelease"
          metadata = {
            name      = "agent-substrate-crds"
            namespace = "ate-system"
          }
          spec = {
            interval = "15m"
            timeout  = "5m"
            chart = {
              kind = "OCIRepository"
              spec = {
                interval = "6h"
                url      = "oci://ghcr.io/kagent-dev/substrate/helm/substrate-crds"
                ref = {
                  tag = "1.0.0" # renovate: datasource=docker depName=ghcr.io/kagent-dev/substrate/helm/substrate-crds depType=helm_regex
                }
              }
            }
            releaseName = "agent-substrate-crds"
            install = {
              createNamespace = true
              remediation = {
                retries = -1
              }
            }
            upgrade = {
              remediation = {
                retries = -1
              }
            }
            test = {
              enable = false
            }
            values = {
            }
          }
        },

        # NS
        {
          apiVersion = "v1"
          kind       = "Namespace"
          metadata = {
            name = "ate-system"
            annotations = {
              "kustomize.toolkit.fluxcd.io/prune" = "disabled"
            }
          }
        },
      ] :
      yamlencode(m)
    ])
    "kustomization.yaml" = yamlencode({
      apiVersion = "kustomize.config.k8s.io/v1beta1"
      kind       = "Kustomization"
      resources = [
        "manifest.yaml"
      ]
    })
  }

  bucket_name  = "fluxcd"
  object_name  = "agent-substrate-crds/${each.key}"
  content_type = "application/yaml"
  content      = each.value

  depends_on = [
    minio_s3_bucket.static-bucket["fluxcd"],
  ]
}