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

variable "kubernetes_domain" {
  type = string
}