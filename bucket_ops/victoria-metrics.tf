locals {
  victoria-metrics_name      = "vm"
  victoria-metrics_namespace = "monitoring"
  victoria-metrics-mcp_name  = "${local.victoria-metrics_name}mcp"
  victoria-logs-mcp_name     = "vlmcp"
}

resource "minio_s3_object" "fluxcd-victoria-metrics" {
  for_each = {
    "manifest.yaml" = join("\n---\n", [
      for _, m in concat([
        {
          apiVersion = "source.toolkit.fluxcd.io/v1"
          kind       = "OCIRepository"
          metadata = {
            name      = local.victoria-metrics_name
            namespace = local.victoria-metrics_namespace
          }
          spec = {
            interval = "6h"
            url      = "oci://ghcr.io/victoriametrics/helm-charts/victoria-metrics-k8s-stack"
            ref = {
              tag = "0.100.0" # renovate: datasource=docker depName=ghcr.io/victoriametrics/helm-charts/victoria-metrics-k8s-stack depType=helm_regex
            }
          }
        },
        {
          apiVersion = "helm.toolkit.fluxcd.io/v2"
          kind       = "HelmRelease"
          metadata = {
            name      = local.victoria-metrics_name
            namespace = local.victoria-metrics_namespace
          }
          spec = {
            interval = "15m"
            timeout  = "5m"
            chartRef = {
              kind      = "OCIRepository"
              name      = local.victoria-metrics_name
              namespace = local.victoria-metrics_namespace
            }
            releaseName = local.victoria-metrics_name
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
              global = {
                cluster = {
                  dnsDomain = local.domains.kubernetes
                }
              }
              victoria-metrics-operator = {
                enabled = true
                operator = {
                  enable_converter_ownership = true # delete VM CRD when equivalent prometheus CRD is removed
                  gateway_support            = true
                }
              }
              defaultDashboards = {
                enabled = false
              }
              vmsingle = {
                enabled = false
              }
              alertmanager = {
                enabled = true
                config = {
                  route = {
                    receiver        = "slack-monitoring"
                    group_by        = ["alertgroup", "job"]
                    group_wait      = "30s"
                    group_interval  = "5m"
                    repeat_interval = "12h"
                    routes = [
                      {
                        matchers = [
                          "severity=~\"info|warning|critical\"",
                        ]
                        receiver = "slack-monitoring"
                        continue = true
                      },
                    ]
                  }
                  inhibit_rules = [
                    {
                      target_matchers = [
                        "severity=~\"warning|info\"",
                      ]
                      source_matchers = [
                        "severity=critical",
                      ]
                      equal = [
                        "cluster",
                        "namespace",
                        "alertname",
                      ]
                    },
                    {
                      target_matchers = [
                        "severity=info",
                      ]
                      source_matchers = [
                        "severity=warning",
                      ]
                      equal = [
                        "cluster",
                        "namespace",
                        "alertname",
                      ]
                    },
                    {
                      target_matchers = [
                        "severity=info",
                      ]
                      source_matchers = [
                        "alertname=InfoInhibitor",
                      ]
                      equal = [
                        "cluster",
                        "namespace",
                      ]
                    },
                  ]
                  receivers = [
                    {
                      name = "slack-monitoring"
                      slack_configs = [
                        {
                          api_url       = var.slack_alert_webhook
                          channel       = "#bot"
                          send_resolved = true
                          title         = "{{ template \"slack.monzo.title\" . }}"
                          icon_emoji    = "{{ template \"slack.monzo.icon_emoji\" . }}"
                          color         = "{{ template \"slack.monzo.color\" . }}"
                          text          = "{{ template \"slack.monzo.text\" . }}"
                        },
                      ]
                    },
                  ]
                }
              }
              vlcluster = {
                enabled = true
                spec = {
                  vlstorage = {
                    retentionPeriod = "72h"
                    resources = {
                      requests = {
                        memory = "256Mi"
                      }
                      limits = {
                        memory = "512Mi"
                      }
                    }
                  }
                  vlselect = {
                    enabled = true
                    resources = {
                      requests = {
                        memory = "64Mi"
                      }
                      limits = {
                        memory = "128Mi"
                      }
                    }
                  }
                  vlinsert = {
                    enabled = true
                    resources = {
                      requests = {
                        memory = "64Mi"
                      }
                      limits = {
                        memory = "128Mi"
                      }
                    }
                  }
                }
              }
              vlagent = {
                enabled = true
                spec = {
                  port = tostring(local.host_ports.vlagent)
                  containers = [
                    {
                      name = "vlagent"
                      ports = [
                        { # override for default "http" config
                          containerPort = local.host_ports.vlagent
                          name          = "http"
                          protocol      = "TCP"
                          hostPort      = local.host_ports.vlagent # add this field to default to allow hitting this service from host
                          hostIP        = "127.0.0.1"
                        },
                      ]
                    },
                  ]
                  securityContext = {
                    seLinuxOptions = {
                      type = "spc_t" # allow hostPath mount to /var/lib/vlagent-data
                    }
                  }
                  extraArgs = {
                    "journald.streamFields" = "_HOSTNAME,_SYSTEMD_UNIT,_TRANSPORT"
                    tls                     = "true"
                    tlsCertFile             = "/etc/vlagent/tls.crt"
                    tlsKeyFile              = "/etc/vlagent/tls.key"
                  }
                  volumeMounts = [
                    {
                      name      = "vlagent-tls"
                      mountPath = "/etc/vlagent"
                    },
                  ]
                  volumes = [
                    {
                      name = "vlagent-tls"
                      secret = {
                        secretName = "${local.victoria-metrics_name}-vlagent-tls"
                      }
                    },
                  ]
                  resources = {
                    requests = {
                      memory = "128Mi"
                    }
                    limits = {
                      memory = "256Mi"
                    }
                  }
                }
              }
              vmcluster = {
                enabled = true
                spec = {
                  retentionPeriod = "24h"
                  vmstorage = {
                    extraArgs = {
                      "dedup.minScrapeInterval" = "30s"
                    }
                    resources = {
                      requests = {
                        memory = "1Gi"
                      }
                      limits = {
                        memory = "2Gi"
                      }
                    }
                  }
                  vmselect = {
                    extraArgs = {
                      "dedup.minScrapeInterval"    = "30s"
                      enableMultitenancyViaHeaders = "true"
                    }
                    resources = {
                      requests = {
                        memory = "256Mi"
                      }
                      limits = {
                        memory = "256Mi"
                      }
                    }
                  }
                  vminsert = {
                    extraArgs = {
                      maxLabelsPerTimeseries       = "200"
                      enableMultitenancyViaHeaders = "true"
                    }
                    resources = {
                      requests = {
                        memory = "256Mi"
                      }
                      limits = {
                        memory = "384Mi"
                      }
                    }
                  }
                }
              }
              vmalert = {
                enabled = true
                spec = {
                  replicaCount = 1 # need to handle some duplicate errors if adding more replicas
                  resources = {
                    requests = {
                      memory = "64Mi"
                    }
                    limits = {
                      memory = "128Mi"
                    }
                  }
                }
              }
              vmagent = {
                enabled = true
                spec = {
                  scrapeInterval = "30s"
                  replicaCount   = 2
                  extraArgs = {
                    "promscrape.maxScrapeSize" = "64MB"
                  }
                  globalScrapeMetricRelabelConfigs = [
                    {
                      action = "labeldrop"
                      regex  = "(feature_node_kubernetes_io_.*|beta_amd_com_.*|amd_com_.*|nvidia_com_.*)" # drop excessive labels from NFD
                    },
                  ]
                  # https://docs.victoriametrics.com/operator/api/#vmagentspec-inlinescrapeconfig
                  inlineScrapeConfig = yamlencode([
                    {
                      job_name = "cri-o"
                      scheme   = "https"
                      tls_config = {
                        ca_file = "/var/run/secrets/kubernetes.io/serviceaccount/ca.crt"
                      }
                      bearer_token_file = "/var/run/secrets/kubernetes.io/serviceaccount/token"
                      kubernetes_sd_configs = [
                        {
                          role = "node"
                        },
                      ]
                      relabel_configs = [
                        {
                          source_labels = ["__meta_kubernetes_node_address_InternalIP"]
                          regex         = "(.+)"
                          target_label  = "__address__"
                          replacement   = "$1:${local.host_ports.crio_metrics}"
                        },
                        {
                          source_labels = ["__meta_kubernetes_node_address_InternalIP"]
                          regex         = "(.+)"
                          target_label  = "instance"
                          replacement   = "$1:${local.host_ports.crio_metrics}"
                        },
                        {
                          source_labels = ["__meta_kubernetes_node_address_Hostname"]
                          action        = "replace"
                          target_label  = "node"
                        },
                      ]
                    },
                  ])
                  resources = {
                    requests = {
                      memory = "256Mi"
                    }
                    limits = {
                      memory = "256Mi"
                      cpu    = "1"
                    }
                  }
                }
                rbac = {
                  namespaced = false
                  rules = [
                    {
                      nonResourceURLs = ["/metrics", "/metrics/resources", "/metrics/slis"]
                      verbs           = ["get"]
                    },
                  ]
                }
              }
              vmauth = {
                enabled = true
                spec = {
                  selectAllByDefault = true
                  httpRoute = {
                    parentRefs = [
                      {
                        name      = local.services.cilium.name
                        namespace = local.services.cilium.namespace
                      },
                    ]
                    hostnames = [
                      local.endpoints.victoria-metrics.hostname,
                      local.endpoints.victoria-logs.hostname,
                      local.endpoints.prometheus.hostname,
                    ]
                  }
                  # TODO: add SSO when this is released https://github.com/VictoriaMetrics/operator/pull/2706
                  unauthorizedUserAccessSpec = {
                    discover_backend_ips = true
                    targetRefs = [
                      {
                        crd = {
                          kind      = "VMCluster/vmselect"
                          name      = "${local.victoria-metrics_name}-victoria-metrics-k8s-stack"
                          namespace = local.victoria-metrics_namespace
                        }
                        hosts = [
                          local.endpoints.victoria-metrics.hostname,
                        ]
                        # UI at /select/vmui
                        # query at /select/prometheus/api/*
                        paths = [
                          "/select/.*",
                          "/admin/.*",
                        ]
                      },
                      {
                        crd = {
                          kind      = "VLCluster/vlselect"
                          name      = "${local.victoria-metrics_name}-victoria-metrics-k8s-stack"
                          namespace = local.victoria-metrics_namespace
                        }
                        hosts = [
                          local.endpoints.victoria-logs.hostname,
                        ]
                        # UI at /select/vmui
                        paths = [
                          "/select/.*",
                        ]
                      },
                      {
                        crd = {
                          kind      = "VMCluster/vmselect"
                          name      = "${local.victoria-metrics_name}-victoria-metrics-k8s-stack"
                          namespace = local.victoria-metrics_namespace
                        }
                        hosts = [
                          local.endpoints.prometheus.hostname, # expose prometheus compatible endpoint for kured
                        ]
                        paths = [
                          "/select/prometheus/.*",
                        ]
                      },
                    ]
                  }
                }
              }
              grafana = {
                enabled = false
              }
              kubeControllerManager = {
                enabled = true
                service = {
                  enabled    = true
                  port       = local.host_ports.controller-manager
                  targetPort = local.host_ports.controller-manager
                }
              }
              coreDns = {
                enabled = true
                service = {
                  enabled    = true
                  port       = local.service_ports.coredns_metrics
                  targetPort = local.service_ports.coredns_metrics
                  selector = {
                    k8s-app = "coredns"
                  }
                }
              }
              kubeEtcd = {
                enabled = true
                service = {
                  enabled    = true
                  port       = local.host_ports.etcd_metrics
                  targetPort = local.host_ports.etcd_metrics
                }
                vmScrape = {
                  spec = {
                    endpoints = [
                      {
                        port   = "http-metrics"
                        scheme = "http" # hit insecure dedicated metrics port
                      },
                    ]
                  }
                }
              }
              kubeScheduler = {
                enabled = true
                service = {
                  enabled    = true
                  port       = local.host_ports.scheduler
                  targetPort = local.host_ports.scheduler
                }
              }
              kubeProxy = {
                enabled = false # using cilium to replace kubeProxy
              }
              prometheus-node-exporter = {
                enabled = true
                resources = {
                  requests = {
                    memory = "48Mi"
                  }
                  limits = {
                    memory = "64Mi"
                  }
                }
              }
              kube-state-metrics = {
                enabled  = true
                replicas = 2
                /* This allows kube-state-metrics rule to work, but likely causes flakiness with KubePodNotReady check
                prometheus = {
                  monitor = {
                    enabled = true
                  }
                }
                selfMonitor = {
                  enabled = true
                }
                */
                resources = {
                  limits = {
                    memory = "128Mi"
                  }
                }
              }
              kubelet = {
                enabled = true
              }
              defaultRules = {
                enabled = true
                groups = {
                  kube-state-metrics = {
                    enabled = false # requires kube-state-metrics selfMonitor
                  }
                  kubernetes-apps = {
                    rules = {
                      /*
                      wrap subcommand
                      kube_statefulset_replicas{job="kube-state-metrics",namespace=~".*"} != kube_statefulset_status_replicas_updated{job="kube-state-metrics",namespace=~".*"}
                      in max by (namespace, statefulset, job, cluster) to handle dupes that may occur from time to time
                      */
                      /*
                      KubeStatefulSetUpdateNotRolledOut = {
                        spec = {
                          expr = <<-EOF
                          (
                            max by (namespace, statefulset, job, cluster) (
                              kube_statefulset_status_current_revision{job="kube-state-metrics", namespace=~".*"}
                              unless
                              kube_statefulset_status_update_revision{job="kube-state-metrics", namespace=~".*"}
                            )
                            * on(namespace, statefulset, job, cluster)
                            max by (namespace, statefulset, job, cluster) (
                              kube_statefulset_replicas{job="kube-state-metrics", namespace=~".*"}
                              !=
                              kube_statefulset_status_replicas_updated{job="kube-state-metrics", namespace=~".*"}
                            )
                          )
                          and on(namespace, statefulset, job, cluster)
                          max by (namespace, statefulset, job, cluster) (
                            changes(kube_statefulset_status_replicas_updated{job="kube-state-metrics", namespace=~".*"}[5m]) == 0
                          )
                          EOF
                        }
                      }
                      */
                    }
                  }
                  vmcluster = {
                    rules = {
                      /*
                      in vmcluster mode:
                      vm_rows_inserted_total by job returns all inserts as vminsert jobs. vmstore returns 0 inserts.
                      vm_slow_row_inserts_total returns all inserts as vmstore jobs.
                      This causes a divide by 0 error for vmstore metrics.

                      Change rules to drop "by (job)"
                      */
                      TooHighSlowInsertsRate = {
                        spec = {
                          expr = "(sum(rate(vm_slow_row_inserts_total[5m])) / sum(rate(vm_rows_inserted_total[5m]))) > 0.05"
                        }
                      }
                      TooHighChurnRate = {
                        spec = {
                          expr = "(sum(rate(vm_new_timeseries_created_total[5m])) / sum(rate(vm_rows_inserted_total[5m]))) > 0.10"
                        }
                      }
                    }
                  }
                  node-exporter = {
                    rules = {
                      # modify default 90% threshold to 95%
                      NodeMemoryHighUtilization = {
                        spec = {
                          expr = "(100 - ((node_memory_MemAvailable_bytes{job=\"node-exporter\"} / node_memory_MemTotal_bytes{job=\"node-exporter\"}) * 100)) > 95"
                        }
                      }
                    }
                  }
                }
              }
              extraObjects = [
                # TODO: this should be applied as an extraRules entry in vmauth/httproute but it is not working currently
                {
                  apiVersion = "gateway.networking.k8s.io/v1"
                  kind       = "HTTPRoute"
                  metadata = {
                    name      = "${local.victoria-metrics_name}-vmui-redirect"
                    namespace = local.victoria-metrics_namespace
                  }
                  spec = {
                    parentRefs = [
                      {
                        name      = local.services.cilium.name
                        namespace = local.services.cilium.namespace
                      },
                    ]
                    hostnames = [
                      local.endpoints.victoria-metrics.hostname,
                      local.endpoints.victoria-logs.hostname,
                    ]
                    rules = [
                      {
                        matches = [
                          {
                            path = {
                              type  = "Exact"
                              value = "/"
                            }
                          },
                        ]
                        filters = [
                          {
                            type = "RequestRedirect"
                            requestRedirect = {
                              path = {
                                type            = "ReplaceFullPath"
                                replaceFullPath = "/select/vmui/"
                              }
                              statusCode = 302
                            }
                          },
                        ]
                      },
                    ]
                  }
                },
              ]
            }
          }
        },

        # vlagent server cert
        {
          apiVersion = "cert-manager.io/v1"
          kind       = "Certificate"
          metadata = {
            name      = "${local.victoria-metrics_name}-vlagent-tls"
            namespace = local.victoria-metrics_namespace
          }
          spec = {
            secretName = "${local.victoria-metrics_name}-vlagent-tls"
            isCA       = false
            privateKey = {
              algorithm = "ECDSA"
              size      = 521
            }
            commonName = local.victoria-metrics_name
            usages = [
              "key encipherment",
              "digital signature",
            ]
            ipAddresses = [
              "127.0.0.1",
            ]
            dnsNames = [
              "localhost",
            ]
            issuerRef = {
              name = local.cert_issuers.ca_internal
              kind = "ClusterIssuer"
            }
          }
        },

        # metrics MCP
        {
          apiVersion = "source.toolkit.fluxcd.io/v1"
          kind       = "OCIRepository"
          metadata = {
            name      = local.victoria-metrics-mcp_name
            namespace = local.victoria-metrics_namespace
          }
          spec = {
            interval = "6h"
            url      = "oci://ghcr.io/victoriametrics/helm-charts/victoria-metrics-mcp"
            ref = {
              tag = "0.5.0" # renovate: datasource=docker depName=ghcr.io/victoriametrics/helm-charts/victoria-metrics-mcp depType=helm_regex
            }
          }
        },
        {
          apiVersion = "helm.toolkit.fluxcd.io/v2"
          kind       = "HelmRelease"
          metadata = {
            name      = local.victoria-metrics-mcp_name
            namespace = local.victoria-metrics_namespace
          }
          spec = {
            interval = "15m"
            timeout  = "5m"
            chartRef = {
              kind      = "OCIRepository"
              name      = local.victoria-metrics-mcp_name
              namespace = local.victoria-metrics_namespace
            }
            releaseName = local.victoria-metrics-mcp_name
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
              vm = {
                type       = "cluster"
                entrypoint = "https://${local.endpoints.victoria-metrics.hostname}"
              }
              resources = {
                requests = {
                  memory = "640Mi"
                }
                limits = {
                  memory = "1Gi"
                }
              }
              scrape = {
                enabled = true
              }
            }
          }
        },

        # logs MCP
        {
          apiVersion = "source.toolkit.fluxcd.io/v1"
          kind       = "OCIRepository"
          metadata = {
            name      = local.victoria-logs-mcp_name
            namespace = local.victoria-metrics_namespace
          }
          spec = {
            interval = "6h"
            url      = "oci://ghcr.io/victoriametrics/helm-charts/victoria-logs-mcp"
            ref = {
              tag = "0.2.0" # renovate: datasource=docker depName=ghcr.io/victoriametrics/helm-charts/victoria-logs-mcp depType=helm_regex
            }
          }
        },
        {
          apiVersion = "helm.toolkit.fluxcd.io/v2"
          kind       = "HelmRelease"
          metadata = {
            name      = local.victoria-logs-mcp_name
            namespace = local.victoria-metrics_namespace
          }
          spec = {
            interval = "15m"
            timeout  = "5m"
            chartRef = {
              kind      = "OCIRepository"
              name      = local.victoria-logs-mcp_name
              namespace = local.victoria-metrics_namespace
            }
            releaseName = local.victoria-logs-mcp_name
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
              vl = {
                entrypoint = "https://${local.endpoints.victoria-logs.hostname}"
              }
              resources = {
                requests = {
                  memory = "640Mi"
                }
                limits = {
                  memory = "1Gi"
                }
              }
              scrape = {
                enabled = true
              }
            }
          }
        },

        # NS
        {
          apiVersion = "v1"
          kind       = "Namespace"
          metadata = {
            name = local.victoria-metrics_namespace
            annotations = {
              "kustomize.toolkit.fluxcd.io/prune" = "disabled"
            }
          }
        },
        ], [

        # MCP service for agentgateway
        # needs appProtocol: agentgateway.dev/mcp
        for _, c in [
          {
            name     = "victoria-metrics-mcp"
            instance = local.victoria-metrics-mcp_name
          },
          {
            name     = "victoria-logs-mcp"
            instance = local.victoria-logs-mcp_name
          },
        ] :
        {
          apiVersion = "v1"
          kind       = "Service"
          metadata = {
            name      = c.instance
            namespace = local.victoria-metrics_namespace
            labels = {
              agentgateway-mcp = c.instance
            }
          }
          spec = {
            type      = "ClusterIP"
            clusterIP = "None"
            selector = {
              "app.kubernetes.io/instance" = c.instance
              "app.kubernetes.io/name"     = c.name
            }
            ports = [
              {
                name        = "mcp"
                protocol    = "TCP"
                port        = 8080
                targetPort  = "http"
                appProtocol = "agentgateway.dev/mcp"
              },
            ]
          }
        }
      ]) :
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
  object_name  = "victoria-metrics/${each.key}"
  content_type = "application/yaml"
  content      = each.value

  depends_on = [
    minio_s3_bucket.static-bucket["fluxcd"],
  ]
}