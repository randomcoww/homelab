module "substrate" {
  source            = "./modules/substrate"
  name              = "substrate"
  namespace         = "ate-system"
  ca_issuer_name    = local.cert_issuers.ca_internal
  kubernetes_domain = local.domains.kubernetes
}

resource "minio_s3_object" "fluxcd-substrate" {
  for_each = {
    "manifest.yaml" = join("\n---\n", module.substrate.manifests)
    "kustomization.yaml" = yamlencode({
      apiVersion = "kustomize.config.k8s.io/v1beta1"
      kind       = "Kustomization"
      resources = [
        "manifest.yaml"
      ]
    })
  }

  bucket_name  = "fluxcd"
  object_name  = "substrate/${each.key}"
  content_type = "application/yaml"
  content      = each.value

  depends_on = [
    minio_s3_bucket.static-bucket["fluxcd"],
  ]
}
