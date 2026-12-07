# ---------------------------------------------------------------------------
# EKS Auto Mode — EBS CSI storage class
# EKS Auto Mode uses the ebs.csi.aws.com provisioner (CSI); the in-tree
# gp2 (kubernetes.io/aws-ebs) provisioner is unavailable.  Create a gp3
# StorageClass backed by the CSI driver and mark it default so all PVCs
# (MariaDB, Prometheus, etc.) are satisfied.
# ---------------------------------------------------------------------------

resource "kubernetes_storage_class_v1" "gp3" {
  count = var.eks_cluster_name != "" ? 1 : 0

  metadata {
    name = "gp3"
    annotations = {
      "storageclass.kubernetes.io/is-default-class" = "true"
    }
  }

  storage_provisioner    = "ebs.csi.eks.amazonaws.com"
  reclaim_policy         = "Delete"
  volume_binding_mode    = "WaitForFirstConsumer"
  allow_volume_expansion = true

  parameters = {
    type      = "gp3"
    encrypted = "true"
  }
}

# Remove the default annotation from the old in-tree gp2 class so there is
# only one default StorageClass (Kubernetes rejects multiple defaults).
resource "kubernetes_annotations" "gp2_non_default" {
  count       = var.eks_cluster_name != "" ? 1 : 0
  api_version = "storage.k8s.io/v1"
  kind        = "StorageClass"
  force       = true
  metadata {
    name = "gp2"
  }
  annotations = {
    "storageclass.kubernetes.io/is-default-class" = "false"
  }

  depends_on = [kubernetes_storage_class_v1.gp3]
}

# ---------------------------------------------------------------------------
# EKS Auto Mode — Platform NodePool
# Only created when eks_cluster_name is set (AWS provider path).
# EKS Auto Mode uses karpenter.sh/v1 NodePool natively — EC2NodeClass is not
# available; Auto Mode manages node provisioning internally.
# Untainted pool for everything that isn't a challenge (CTFd, MariaDB, Redis,
# monitoring, ArgoCD, ...), mirroring the Hetzner agent nodes. Challenge
# containers are attacker-controlled, so they are kept on the challs pools
# and away from the platform. The weight makes Karpenter provision here first
# for pods that don't require the challenge node label. Both architectures are
# allowed, so amd64-only images (e.g. ctfd-exporter) also run here.
# ---------------------------------------------------------------------------

resource "kubernetes_manifest" "platform_node_pool" {
  count = var.eks_cluster_name != "" ? 1 : 0

  manifest = {
    apiVersion = "karpenter.sh/v1"
    kind       = "NodePool"
    metadata = {
      name = "platform"
    }
    spec = {
      weight = 10
      template = {
        metadata = {
          labels = {
            "cluster.ctfpilot.com/node" = "agent"
            "node-pool"                 = "platform"
          }
        }
        spec = {
          nodeClassRef = {
            group = "eks.amazonaws.com"
            kind  = "NodeClass"
            name  = "default"
          }
          requirements = [
            { key = "kubernetes.io/arch", operator = "In", values = ["arm64", "amd64"] },
            { key = "karpenter.sh/capacity-type", operator = "In", values = ["on-demand"] },
          ]
        }
      }
      limits = {
        cpu    = "200"
        memory = "400Gi"
      }
      # Same disruption settings as the challs pool: never repack running
      # platform pods (MariaDB Galera, Redis) or replace drifted nodes mid-event.
      disruption = {
        consolidationPolicy = "WhenEmpty"
        consolidateAfter    = "10m"
        budgets = [
          { nodes = "0", reasons = ["Drifted"] },
          { nodes = "10%" },
        ]
      }
    }
  }
}

# ---------------------------------------------------------------------------
# EKS Auto Mode — Challs NodePool
# Only created when eks_cluster_name is set (AWS provider path).
# Default pool for challenges (arm64). Tainted
# cluster.ctfpilot.com/node=scaler:PreferNoSchedule like the Hetzner challenge
# nodes, which the challenge templates tolerate, so platform pods prefer the
# platform pool above. amd64 challenges opt in to the pwn-challs pool below.
# ---------------------------------------------------------------------------

resource "kubernetes_manifest" "challs_node_pool" {
  count = var.eks_cluster_name != "" ? 1 : 0

  manifest = {
    apiVersion = "karpenter.sh/v1"
    kind       = "NodePool"
    metadata = {
      name = "challs"
    }
    spec = {
      template = {
        metadata = {
          labels = {
            "cluster.ctfpilot.com/node" = "scaler"
            "node-pool"                 = "challs"
          }
        }
        spec = {
          nodeClassRef = {
            group = "eks.amazonaws.com"
            kind  = "NodeClass"
            name  = "default"
          }
          taints = [{
            key    = "cluster.ctfpilot.com/node"
            value  = "scaler"
            effect = "PreferNoSchedule"
          }]
          requirements = [
            { key = "kubernetes.io/arch", operator = "In", values = ["arm64"] },
            { key = "karpenter.sh/capacity-type", operator = "In", values = ["on-demand"] },
          ]
        }
      }
      limits = {
        cpu    = "1000"
        memory = "1000Gi"
      }
      # Only remove empty nodes. The default (WhenEmptyOrUnderutilized, 0s)
      # evicts running pods to repack nodes, which restarts players' instances
      # and moves CTFd/DB/Redis pods mid-event.
      # Drifted budget 0: EKS Auto Mode ships new node AMIs regularly and
      # Karpenter would otherwise replace every drifted node, evicting
      # running instances and platform pods. Roll AMIs outside the event by
      # removing this budget.
      disruption = {
        consolidationPolicy = "WhenEmpty"
        consolidateAfter    = "10m"
        budgets = [
          { nodes = "0", reasons = ["Drifted"] },
          { nodes = "10%" },
        ]
      }
    }
  }
}

# ---------------------------------------------------------------------------
# EKS Auto Mode — Pwn Challs NodePool (amd64)
# Only created when eks_cluster_name is set (AWS provider path).
# Heap/tcache-style pwn challenges depend on glibc's real x86-64 chunk
# layout and are therefore built/pushed as linux/amd64, unlike other
# challenges which target the default arm64 "challs" pool above.
# Uses its own hard taint (distinct from the "challs" pool's shared
# cluster.ctfpilot.com/node=scaler taint) so only pods that carry a matching
# toleration can land here — a nodeSelector alone isn't enough to keep other
# workloads off this pool, since NodePool `requirements` only constrain what
# Karpenter provisions, not which pods the scheduler places on existing
# nodes. Pwn challenges must add:
#   tolerations:
#     - key: cluster.ctfpilot.com/node
#       value: pwn-scaler
#       effect: NoSchedule
# Limits are kept small since this is expected to host only a handful of
# pwn challenge pods at a time; raise if that assumption stops holding.
# ---------------------------------------------------------------------------

resource "kubernetes_manifest" "pwn_challs_node_pool" {
  count = var.eks_cluster_name != "" ? 1 : 0

  manifest = {
    apiVersion = "karpenter.sh/v1"
    kind       = "NodePool"
    metadata = {
      name = "pwn-challs"
    }
    spec = {
      template = {
        metadata = {
          labels = {
            "cluster.ctfpilot.com/node" = "scaler"
            "node-pool"                 = "pwn-challs"
          }
        }
        spec = {
          nodeClassRef = {
            group = "eks.amazonaws.com"
            kind  = "NodeClass"
            name  = "default"
          }
          taints = [{
            key    = "cluster.ctfpilot.com/node"
            value  = "pwn-scaler"
            effect = "NoSchedule"
          }]
          requirements = [
            { key = "kubernetes.io/arch", operator = "In", values = ["amd64"] },
            { key = "karpenter.sh/capacity-type", operator = "In", values = ["on-demand"] },
          ]
        }
      }
      limits = {
        cpu    = "100"
        memory = "100Gi"
      }
      # Only remove empty nodes. The default (WhenEmptyOrUnderutilized, 0s)
      # evicts running pods to repack nodes, which restarts players' instances
      # and moves CTFd/DB/Redis pods mid-event.
      # Drifted budget 0: EKS Auto Mode ships new node AMIs regularly and
      # Karpenter would otherwise replace every drifted node, evicting
      # running instances and platform pods. Roll AMIs outside the event by
      # removing this budget.
      disruption = {
        consolidationPolicy = "WhenEmpty"
        consolidateAfter    = "10m"
        budgets = [
          { nodes = "0", reasons = ["Drifted"] },
          { nodes = "10%" },
        ]
      }
    }
  }
}
