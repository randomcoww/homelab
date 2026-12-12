resource "minio_s3_object" "fluxcd-trust-manager" {
  for_each = {
    "manifest.yaml" = join("\n---\n", [
      for _, m in [
        {
          apiVersion = "source.toolkit.fluxcd.io/v1"
          kind       = "OCIRepository"
          metadata = {
            name      = "trust-manager"
            namespace = local.services.cert-manager.namespace
          }
          spec = {
            interval = "6h"
            url      = "oci://quay.io/jetstack/charts/trust-manager"
            ref = {
              tag = "0.26.0" # renovate: datasource=docker depName=quay.io/jetstack/charts/trust-manager depType=helm_regex
            }
          }
        },
        {
          apiVersion = "helm.toolkit.fluxcd.io/v2"
          kind       = "HelmRelease"
          metadata = {
            name      = "trust-manager"
            namespace = local.services.cert-manager.namespace
          }
          spec = {
            interval = "15m"
            timeout  = "5m"
            chartRef = {
              kind      = "OCIRepository"
              name      = "trust-manager"
              namespace = local.services.cert-manager.namespace
            }
            releaseName = "trust-manager"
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
              replicaCount = 1
              podDisruptionBudget = {
                enabled      = false
                minAvailable = 1
              }
              app = {
                trust = {
                  namespace = local.services.cert-manager.namespace
                }
                metrics = {
                  service = {
                    enabled = true
                    servicemonitor = {
                      enabled = true
                    }
                  }
                }
              }
              secretTargets = {
                enabled = true
                authorizedSecrets = [
                  "trust-manager-ca-internal",
                  "trust-manager-ca-internal-bundle",
                ]
              }
            }
          }
        },

        # TODO: migrate internal + well known CA bundle to ClusterTrustBundle
        {
          apiVersion = "certificates.k8s.io/v1"
          kind       = "ClusterTrustBundle"
          metadata = {
            name = "trust-bundle-ca-internal"
          }
          spec = {
            trustBundle = <<-EOF
            ${chomp(data.terraform_remote_state.host.outputs.internal_ca.cert_pem)}
            EOF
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
  object_name  = "trust-manager/${each.key}"
  content_type = "application/yaml"
  content      = each.value

  depends_on = [
    minio_s3_bucket.static-bucket["fluxcd"],
  ]
}
