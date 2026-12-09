resource "minio_s3_bucket" "ate-snapshots" {
  bucket         = "ate-snapshots"
  acl            = "private"
  force_destroy  = true
  object_locking = false
}

resource "minio_iam_user" "ate-snapshots" {
  name          = "ate-snapshots"
  force_destroy = true
}

resource "minio_iam_policy" "ate-snapshots" {
  name = "ate-snapshots"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:ListBucket",
          "s3:DeleteObject",
          "s3:AbortMultipartUpload",
        ]
        Resource = [
          minio_s3_bucket.ate-snapshots.arn,
          "${minio_s3_bucket.ate-snapshots.arn}/*",
        ]
      },
    ]
  })
}

resource "minio_iam_user_policy_attachment" "ate-snapshots" {
  user_name   = minio_iam_user.ate-snapshots.id
  policy_name = minio_iam_policy.ate-snapshots.id
}

module "substrate" {
  source            = "./modules/substrate"
  name              = "substrate"
  namespace         = "ate-system"
  ca_issuer_name    = local.cert_issuers.ca_internal
  kubernetes_domain = local.domains.kubernetes
  minio_endpoint    = "https://${local.services.minio.name}.${local.services.minio.namespace}:${local.service_ports.minio}"
  minio_user        = minio_iam_user.ate-snapshots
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
