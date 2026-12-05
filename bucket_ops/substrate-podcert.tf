resource "minio_s3_object" "fluxcd-substrate-podcert" {
  for_each = {
    "manifest.yaml" = join("\n---\n", [
      for _, m in [
        {
          apiVersion = "helm.toolkit.fluxcd.io/v2"
          kind       = "HelmRelease"
          metadata = {
            name      = "substrate-podcert"
            namespace = "podcertificate-controller-system"
          }
          spec = {
            interval = "15m"
            timeout  = "5m"
            chart = {
              kind = "OCIRepository"
              spec = {
                interval = "6h"
                url      = "oci://ghcr.io/kagent-dev/substrate/helm/substrate-podcert"
                ref = {
                  tag = "1.0.1" # renovate: datasource=docker depName=ghcr.io/kagent-dev/substrate/helm/substrate-podcert depType=helm_regex
                }
              }
            }
            releaseName = "substrate-podcert"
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
              postgresClientNamespace = "ate-system"
            }
          }
        },

        # NS
        {
          apiVersion = "v1"
          kind       = "Namespace"
          metadata = {
            name = "podcertificate-controller-system"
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
  object_name  = "substrate-podcert/${each.key}"
  content_type = "application/yaml"
  content      = each.value

  depends_on = [
    minio_s3_bucket.static-bucket["fluxcd"],
  ]
}