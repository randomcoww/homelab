variable "name" {
  type = string
}

variable "namespace" {
  type = string
}

variable "release" {
  type    = string
  default = "0.1.0"
}

variable "ca_issuer_name" {
  type = string
}

variable "github_oidc_client_id" {
  type = string
}

variable "github_oidc_client_secret" {
  type = string
}

variable "github_usernames" {
  type = list(string)
}

variable "ingress_hostname" {
  type = string
}

variable "gateway_ref" {
  type = any
}