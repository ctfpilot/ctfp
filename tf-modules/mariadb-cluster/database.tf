resource "kubernetes_manifest" "maxscale" {
  manifest = {
    apiVersion = "k8s.mariadb.com/v1alpha1"
    kind       = "MaxScale"

    metadata = {
      name      = var.cluster_name
      namespace = var.namespace
    }

    spec = {

      mariaDbRef = {
        name = var.cluster_name
      }

      kubernetesService = {
        type = "ClusterIP"
      }

      guiKubernetesService = {
        type = "ClusterIP"
      }

      metrics = {
        enabled = true
      }
    }
  }
}

resource "kubernetes_manifest" "mariadb-cluster" {
  manifest = {
    apiVersion = "k8s.mariadb.com/v1alpha1"
    kind       = "MariaDB"

    metadata = {
      name      = var.cluster_name
      namespace = var.namespace
    }

    spec = {
      storage = {
        size = "5Gi"

        # # Use cluster longhorn storage class
        # storageClassName = "longhorn"
      }

      replicas = 3

      maxScaleRef = {
        name = kubernetes_manifest.maxscale.manifest.metadata.name
      }

      galera = {
        enabled = true
        primary = {
          podIndex     = 0
          autoFailover = true
        }

        sst                = "mariabackup"
        availableWhenDonor = false
        galeraLibPath      = "/usr/lib/galera/libgalera_smm.so"
        replicaThreads     = 4

        agent = {
          image = "docker-registry3.mariadb.com/mariadb-operator/mariadb-operator:${var.mariadb_version}"
          port  = 5555
          kubernetesAuth = {
            enabled = true
          }
          gracefulShutdownTimeout = "1s"

          # Keeps the agent from being starved under CPU contention, which fails its probes
          resources = {
            requests = {
              cpu    = "50m"
              memory = "64Mi"
            }
            limits = {
              cpu    = "250m"
              memory = "256Mi"
            }
          }

          # Loosen the probe timeout/threshold so a brief scheduling delay
          # under contention doesn't immediately flip the probe to failed.
          livenessProbe = {
            initialDelaySeconds = 20
            periodSeconds       = 10
            timeoutSeconds      = 5
            failureThreshold    = 3
          }

          readinessProbe = {
            initialDelaySeconds = 20
            periodSeconds       = 10
            timeoutSeconds      = 5
            failureThreshold    = 3
          }
        }


        recovery = {
          enabled        = true
          minClusterSize = 1
          # Don't set forceClusterBootstrapInPod: bootstrapping from a fixed pod that is behind
          # can lose data. Without it the operator bootstraps from the most advanced node.
          clusterMonitorInterval  = "10s"
          clusterHealthyTimeout   = "30s"
          clusterBootstrapTimeout = "10m0s"
          podRecoveryTimeout      = "5m0s"
          podSyncTimeout          = "5m0s"

          job = {
            metadata = {
              labels = {
                "sidecar.istio.io/inject" = "false"
              }
            }
            resources = {
              requests = {
                cpu    = "50m"
                memory = "128Mi"
              }
              limits = {
                cpu    = "500m"
                memory = "512Mi"
              }
            }
          }
        }

        initContainer = {
          image = "docker-registry3.mariadb.com/mariadb-operator/mariadb-operator:${var.mariadb_version}"
        }

        initJob = {
          metadata = {
            labels = {
              "sidecar.istio.io/inject" = "false"
            }
          }
          resources = {
            requests = {
              cpu    = "100m"
              memory = "128Mi"
            }
            limits = {
              cpu    = "500m"
              memory = "512Mi"
            }
          }
        }

        config = {
          volumeClaimTemplate = {
            # storageClassName = "longhorn"
            resources = {
              requests = {
                storage = "2Gi"
              }
            }
            accessModes = [
              "ReadWriteOnce"
            ]
          }
        }
      }

      service = {
        type = "ClusterIP"
      }

      connection = {
        secretName = "${var.cluster_name}-conn"
        secretTemplate = {
          key = "dsn"
        }
      }

      primaryService = {
        type = "ClusterIP"
      }

      primaryConnection = {
        secretName = "${var.cluster_name}-conn-primary"
        secretTemplate = {
          key = "dsn"
        }
      }

      secondaryService = {
        type = "ClusterIP"
      }

      secondaryConnection = {
        secretName = "${var.cluster_name}-conn-secondary"
        secretTemplate = {
          key = "dsn"
        }
      }

      affinity = {
        antiAffinityEnabled = var.anti_affinity
      }

      tolerations = [
        {
          key      = "k8s.mariadb.com/ha"
          operator = "Exists"
          effect   = "NoSchedule"
        }
      ]

      # A Galera cluster of 3 loses quorum when 2 nodes are down. "66%" of 3 replicas allowed 2
      # voluntary evictions at once; never allow more than one pod to be taken down at a time.
      podDisruptionBudget = {
        maxUnavailable = 1
      }

      # Stop Karpenter / EKS Auto Mode from consolidating ("Underutilized") or otherwise voluntarily
      # disrupting the database pods. Replacing Galera nodes in quick succession can wipe the
      # cluster state. Forced events (node expiry, spot reclaim, node failure) still respect the PDB.
      podMetadata = {
        annotations = {
          "karpenter.sh/do-not-disrupt" = "true"
        }
      }

      updateStrategy = {
        autoUpdateDataPlane = true
        type                = "RollingUpdate"
        rollingUpdate = {
          maxUnavailable = 1
        }
      }

      priorityClassName = "system-node-critical"

      myCnf = <<EOF
        [mariadb]
        bind-address=*
        default_storage_engine=InnoDB
        binlog_format=row
        innodb_autoinc_lock_mode=2
        max_allowed_packet=256M
		    wsrep_retry_autocommit=5
      EOF

      # Immutable after creation - the MariaDB operator's admission webhook rejects
      # changes to this field on an existing cluster. A new value only takes effect
      # when the MariaDB resource is first created.
      timeZone = var.timezone

      resources = {
        requests = {
          cpu    = "25m"
          memory = "416Mi"
        }
        limits = {
          cpu    = "1500m"
          memory = "2Gi"
        }
      }

      livenessProbe = {
        initialDelaySeconds = 20
        periodSeconds       = 5
        timeoutSeconds      = 5
      }

      readinessProbe = {
        initialDelaySeconds = 20
        periodSeconds       = 5
        timeoutSeconds      = 5
      }

      metrics = {
        enabled = true
      }

      suspend = false
    }
  }

  depends_on = [
    kubernetes_secret_v1.mariadb-cluster
  ]
}
