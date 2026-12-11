output "manifests" {
  value = concat([
    module.secret.manifest,
    module.httproute.manifest,
    ], [
    for _, m in [
      # postgres
      {
        apiVersion = "cert-manager.io/v1"
        kind       = "Certificate"
        metadata = {
          name      = "${var.name}-pg-tls"
          namespace = var.namespace
        }
        spec = {
          secretName = "${var.name}-pg-tls"
          secretTemplate = {
            labels = {
              "cnpg.io/reload" = ""
            }
          }
          isCA = false
          privateKey = {
            algorithm = "ECDSA"
            size      = 521
          }
          commonName = var.name
          usages = [
            "server auth",
          ]
          dnsNames = [
            "${var.name}-pg-rw",
            "${var.name}-pg-rw.${var.namespace}",
            "${var.name}-pg-r",
            "${var.name}-pg-r.${var.namespace}",
            "${var.name}-pg-ro",
            "${var.name}-pg-ro.${var.namespace}",
          ]
          issuerRef = {
            name = var.ca_issuer_name
            kind = "ClusterIssuer"
          }
        }
      },
      {
        apiVersion = "cert-manager.io/v1"
        kind       = "Certificate"
        metadata = {
          name      = "${var.name}-pg-rep-client-tls"
          namespace = var.namespace
        }
        spec = {
          secretName = "${var.name}-pg-rep-client-tls"
          secretTemplate = {
            labels = {
              "cnpg.io/reload" = ""
            }
          }
          isCA = false
          privateKey = {
            algorithm = "ECDSA"
            size      = 521
          }
          commonName = "streaming_replica" # required user name for replication client
          usages = [
            "client auth",
          ]
          issuerRef = {
            name = var.ca_issuer_name
            kind = "ClusterIssuer"
          }
        }
      },
      {
        apiVersion = "postgresql.cnpg.io/v1"
        kind       = "Cluster"
        metadata = {
          name      = "${var.name}-pg"
          namespace = var.namespace
        }
        spec = {
          instances = 2
          certificates = {
            serverTLSSecret      = "${var.name}-pg-tls"
            serverCASecret       = "${var.name}-pg-tls"
            clientCASecret       = "${var.name}-pg-rep-client-tls"
            replicationTLSSecret = "${var.name}-pg-rep-client-tls"
          }
          storage = {
            size = "2Gi"
          }
          bootstrap = {
            initdb = {
              database = local.postgres_database
              owner    = local.postgres_username
            }
          }
          resources = {
            requests = {
              memory = "128Mi"
            }
            limits = {
              memory = "256Mi"
            }
          }
        }
      },
      {
        apiVersion = "monitoring.coreos.com/v1"
        kind       = "PodMonitor"
        metadata = {
          name      = "${var.name}-pg"
          namespace = var.namespace
        }
        spec = {
          selector = {
            matchLabels = {
              "cnpg.io/cluster" = "${var.name}-pg"
            }
          }
          podMetricsEndpoints = [
            {
              port = "metrics"
            },
          ]
        }
      },

      # woodpecker client
      {
        apiVersion = "cert-manager.io/v1"
        kind       = "Certificate"
        metadata = {
          name      = "${var.name}-client-tls"
          namespace = var.namespace
        }
        spec = {
          secretName = "${var.name}-client-tls"
          isCA       = false
          privateKey = {
            algorithm = "ECDSA"
            size      = 521
          }
          commonName = var.name
          usages = [
            "client auth",
          ]
          issuerRef = {
            name = var.ca_issuer_name
            kind = "ClusterIssuer"
          }
        }
      },

      # woodpecker
      {
        apiVersion = "helm.toolkit.fluxcd.io/v2"
        kind       = "HelmRelease"
        metadata = {
          name      = var.name
          namespace = var.namespace
        }
        spec = {
          interval = "15m"
          timeout  = "5m"
          chart = {
            kind = "OCIRepository"
            spec = {
              interval = "6h"
              url      = "oci://ghcr.io/woodpecker-ci/helm/woodpecker"
              ref = {
                tag = "3.7.8" # renovate: datasource=docker depName=ghcr.io/woodpecker-ci/helm/woodpecker depType=helm_regex
              }
            }
          }
          releaseName = var.name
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
            agent = {
              podAnnotations = {
                "checksum/secret" = sha256(module.secret.manifest)
              }
              mapAgentSecret = false
              env = {
                WOODPECKER_SERVER = "${var.name}-server.${var.namespace}:9000"
                WOODPECKER_AGENT_SECRET = {
                  valueFrom = {
                    secretKeyRef = {
                      name = module.secret.name
                      key  = "WOODPECKER_AGENT_SECRET"
                    }
                  }
                }
                WOODPECKER_BACKEND_K8S_NAMESPACE     = var.namespace
                WOODPECKER_BACKEND_K8S_STORAGE_CLASS = "local-path"
                WOODPECKER_BACKEND_K8S_STORAGE_RWX   = "false"
                SSL_CERT_FILE                        = "/etc/ssl/certs/ca-certificates.crt"
              }
              extraVolumes = [
                {
                  name = "ca-trust-bundle"
                  configMap = {
                    name = "trust-manager-ca-internal-bundle"
                  }
                },
              ]
              extraVolumeMounts = [
                {
                  name      = "ca-trust-bundle"
                  mountPath = "/etc/ssl/certs/ca-certificates.crt"
                  subPath   = "ca.crt"
                  readOnly  = true
                },
              ]
            }
            server = {
              podAnnotations = {
                "checksum/secret" = sha256(module.secret.manifest)
                "secret.reloader.stakater.com/reload" = join(",", [
                  "${var.name}-client-tls",
                ])
              }
              metrics = {
                enabled = true
              }
              prometheus = {
                podmonitor = {
                  enabled = true
                }
                rules = {
                  enabled = true
                }
              }
              createAgentSecret = false
              env = {
                PG_URI = {
                  valueFrom = {
                    secretKeyRef = {
                      name = "${var.name}-pg-app"
                      key  = "uri"
                    }
                  }
                }
                WOODPECKER_ADMIN           = join(",", var.github_usernames)
                WOODPECKER_HOST            = "https://${var.ingress_hostname}"
                WOODPECKER_DATABASE_DRIVER = "postgres"
                WOODPECKER_DATABASE_DATASOURCE = join("&", [
                  "$(PG_URI)?sslmode=verify-full",
                  "sslrootcert=${local.client_tls_path}/ca.crt",
                  "sslcert=${local.client_tls_path}/tls.crt",
                  "sslkey=${local.client_tls_path}/tls.key",
                ])
                WOODPECKER_SERVER_ADDR = "0.0.0.0:8000"
                WOODPECKER_GITHUB      = "true"
                SSL_CERT_FILE          = "/etc/ssl/certs/ca-certificates.crt"
              }
              extraSecretNamesForEnvFrom = [
                module.secret.name,
              ]
              extraVolumes = [
                {
                  name = "client-tls"
                  secret = {
                    secretName  = "${var.name}-client-tls"
                    defaultMode = 384
                  }
                },
                {
                  name = "ca-trust-bundle"
                  configMap = {
                    name = "trust-manager-ca-internal-bundle"
                  }
                },
              ]
              extraVolumeMounts = [
                {
                  name      = "client-tls"
                  mountPath = local.client_tls_path
                },
                {
                  name      = "ca-trust-bundle"
                  mountPath = "/etc/ssl/certs/ca-certificates.crt"
                  subPath   = "ca.crt"
                  readOnly  = true
                },
              ]
            }
          }
        }
      },

      # NS
      {
        apiVersion = "v1"
        kind       = "Namespace"
        metadata = {
          name = var.namespace
          annotations = {
            "kustomize.toolkit.fluxcd.io/prune" = "disabled"
          }
        }
      },
    ] :
    yamlencode(m)
  ])
}