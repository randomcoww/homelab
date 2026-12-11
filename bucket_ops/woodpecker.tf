module "woodpecker" {
  source                    = "./modules/woodpecker"
  name                      = "woodpecker"
  namespace                 = "woodpecker"
  ca_issuer_name            = local.cert_issuers.ca_internal
  github_oidc_client_id     = "Ov23liBnpUQDpgQMt0Wf"
  github_oidc_client_secret = "a2bb9f3e3b89e78b1d4ca3af75c34ac04e62928a"
  github_usernames          = ["randomcoww"]
  ingress_hostname          = local.endpoints.woodpecker.hostname
  gateway_ref = {
    name      = local.services.cilium.name
    namespace = local.services.cilium.namespace
  }
}

resource "minio_s3_object" "fluxcd-woodpecker" {
  for_each = {
    "manifest.yaml" = join("\n---\n", module.woodpecker.manifests)
    "kustomization.yaml" = yamlencode({
      apiVersion = "kustomize.config.k8s.io/v1beta1"
      kind       = "Kustomization"
      resources = [
        "manifest.yaml"
      ]
    })
  }

  bucket_name  = "fluxcd"
  object_name  = "woodpecker/${each.key}"
  content_type = "application/yaml"
  content      = each.value

  depends_on = [
    minio_s3_bucket.static-bucket["fluxcd"],
  ]
}