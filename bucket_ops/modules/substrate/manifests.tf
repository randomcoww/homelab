locals {
  pg_database  = "substrate"
  pg_owner     = "substrate_owner_user"
  pg_readwrite = "substrate_readwrite_user"
}

resource "random_password" "pg-owner-password" {
  length           = 32
  override_special = "-_"
}

resource "random_password" "pg-readwrite-password" {
  length           = 32
  override_special = "-_"
}

module "pg-owner-secret" {
  source    = "../../../modules/secret"
  name      = "${var.name}-pg-owner"
  namespace = var.namespace
  app       = var.name
  release   = var.release
  labels = {
    "cnpg.io/reload" = ""
  }
  data = {
    username              = local.pg_owner
    password              = random_password.pg-owner-password.result
    ownerConnectionString = "postgresql://${local.pg_owner}:${random_password.pg-owner-password.result}@${var.name}-pg.${var.namespace}:5432/kagent"
  }
}

module "pg-readwrite-secret" {
  source    = "../../../modules/secret"
  name      = "${var.name}-pg-readwrite"
  namespace = var.namespace
  app       = var.name
  release   = var.release
  labels = {
    "cnpg.io/reload" = ""
  }
  data = {
    username                  = local.pg_readwrite
    password                  = random_password.pg-readwrite-password.result
    readWriteConnectionString = "postgresql://${local.pg_readwrite}:${random_password.pg-readwrite-password.result}@${var.name}-pg.${var.namespace}:5432/kagent"
  }
}

module "configmap" {
  source    = "../../../modules/configmap"
  name      = "ate-api-authentication"
  namespace = var.namespace
  app       = var.name
  release   = var.release
  data = {
    "authentication.yaml" = yamlencode({
      jwtProviders = [
        {
          name   = "kubernetes"
          issuer = "https://kubernetes.default.svc.${var.kubernetes_domain}"
          audiences : [
            "api.${var.namespace}.svc",
          ]
          certificateAuthorityFile = "/var/run/secrets/kubernetes.io/serviceaccount/ca.crt"
          discoveryTokenFile       = "/var/run/secrets/kubernetes.io/serviceaccount/token"
        },
      ]
    })
  }
}

module "minio-user-secret" {
  source    = "../../../modules/secret"
  name      = "${var.name}-minio-user-secret"
  namespace = var.namespace
  app       = var.name
  release   = var.release
  data = merge({
    AWS_ACCESS_KEY_ID     = var.minio_user.id
    AWS_SECRET_ACCESS_KEY = var.minio_user.secret
  })
}