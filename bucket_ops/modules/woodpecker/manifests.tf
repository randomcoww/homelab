locals {
  postgres_database = "woodpecker"
  postgres_username = "woodpecker"
  base_path         = "/var/lib/woodpecker"
  client_tls_path   = "${local.base_path}/client"
}

resource "random_bytes" "grpc-secret" {
  length = 32
}

resource "random_bytes" "agent-secret" {
  length = 32
}

module "httproute" {
  source    = "../../../modules/httproute"
  name      = var.name
  namespace = var.namespace
  app       = var.name
  release   = var.release
  spec = {
    parentRefs = [
      merge({
        kind = "Gateway"
      }, var.gateway_ref),
    ]
    hostnames = [
      var.ingress_hostname,
    ]
    rules = [
      {
        matches = [
          {
            path = {
              type  = "PathPrefix"
              value = "/"
            }
          },
        ]
        backendRefs = [
          {
            name = "${var.name}-server"
            port = 80
          },
        ]
      },
    ]
  }
}

module "secret" {
  source    = "../../../modules/secret"
  name      = var.name
  namespace = var.namespace
  app       = var.name
  release   = var.release
  data = {
    WOODPECKER_GITHUB_CLIENT = var.github_oidc_client_id
    WOODPECKER_GITHUB_SECRET = var.github_oidc_client_secret
    WOODPECKER_GRPC_SECRET   = random_bytes.grpc-secret.hex
    WOODPECKER_AGENT_SECRET  = random_bytes.agent-secret.hex
  }
}