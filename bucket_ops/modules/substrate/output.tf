output "manifests" {
  value = concat([
    module.pg-owner-secret.manifest,
    module.pg-readwrite-secret.manifest,
    module.minio-user-secret.manifest,
    module.configmap.manifest,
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
              database = local.pg_database
              owner    = "substrate_owner"
              postInitSQL = [
                "CREATE ROLE substrate_readwrite NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION;",
              ]
              postInitApplicationSQL = [
                "CREATE SCHEMA substrate AUTHORIZATION substrate_owner;",
                "REVOKE CREATE ON SCHEMA public FROM PUBLIC;",
                "REVOKE ALL ON SCHEMA substrate FROM PUBLIC;",
                "GRANT USAGE ON SCHEMA substrate TO substrate_readwrite;",
                "ALTER DEFAULT PRIVILEGES FOR ROLE substrate_owner IN SCHEMA substrate GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO substrate_readwrite;",
                "ALTER DEFAULT PRIVILEGES FOR ROLE substrate_owner IN SCHEMA substrate GRANT USAGE, SELECT, UPDATE ON SEQUENCES TO substrate_readwrite;",
                "ALTER DEFAULT PRIVILEGES FOR ROLE substrate_owner IN SCHEMA substrate GRANT EXECUTE ON ROUTINES TO substrate_readwrite;",
                "ALTER DEFAULT PRIVILEGES FOR ROLE substrate_owner IN SCHEMA substrate GRANT USAGE ON TYPES TO substrate_readwrite;",
              ]
            }
          }
          managed = {
            roles = [
              {
                name            = "substrate_owner"
                ensure          = "present"
                login           = false
                disablePassword = true
                superuser       = false
                createdb        = false
                createrole      = false
                replication     = false
              },
              {
                name            = "substrate_readwrite"
                ensure          = "present"
                login           = false
                disablePassword = true
                superuser       = false
                createdb        = false
                createrole      = false
                replication     = false
              },
              {
                name        = local.pg_owner
                ensure      = "present"
                login       = true
                inherit     = false
                superuser   = false
                createdb    = false
                createrole  = false
                replication = false
                inRoles = [
                  "substrate_owner",
                ]
                passwordSecret = {
                  name = module.pg-owner-secret.name
                }
              },
              {
                name        = local.pg_readwrite
                ensure      = "present"
                login       = true
                inherit     = false
                superuser   = false
                createdb    = false
                createrole  = false
                replication = false
                inRoles = [
                  "substrate_readwrite",
                ]
                passwordSecret = {
                  name = module.pg-readwrite-secret.name
                }
              },
            ]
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
        apiVersion = "postgresql.cnpg.io/v1"
        kind       = "Database"
        metadata = {
          name      = "${var.name}-substrate"
          namespace = var.namespace
        }
        spec = {
          name  = "substrate"
          owner = "substrate_owner"
          cluster = {
            name = "${var.name}-pg"
          }
          schemas = [
            {
              name   = "substrate"
              owner  = "substrate_owner"
              ensure = "present"
            },
          ]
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

      # substrate
      /*
      TODO: Add substrate-atelet and substrate helm releases
      */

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