# ---------------------------------------------------------------------------
# EKS Auto Mode — Warm pool (overprovisioning)
# Only created when eks_cluster_name is set (AWS provider path).
# Keeps eks_warm_pool_slots[<nodepool>] pod slots free on each NodePool by
# running low-priority pause pods there. Challenge pods (priority 0) preempt
# them and start immediately on an existing node; the evicted placeholders go
# Pending, which makes Karpenter provision a replacement node in the
# background instead of while a player waits.
# Slots, not CPU, are the limit here: a t4g.medium "challs" node allows 15
# pods, 2 of which are DaemonSets, and every instanced challenge is 1 pod.
# ---------------------------------------------------------------------------

locals {
  warm_pool_slots = var.eks_cluster_name != "" ? { for pool, slots in var.eks_warm_pool_slots : pool => slots if slots > 0 } : {}
}

resource "kubernetes_priority_class_v1" "warm_pool" {
  count = length(local.warm_pool_slots) > 0 ? 1 : 0

  metadata {
    name = "warm-pool-placeholder"
  }

  value             = -10
  global_default    = false
  preemption_policy = "Never"
  description       = "Placeholder pods holding spare node capacity. Preempted by any regular pod."
}

resource "kubernetes_namespace_v1" "warm_pool" {
  count = length(local.warm_pool_slots) > 0 ? 1 : 0

  metadata {
    name = "warm-pool"
  }
}

resource "kubernetes_deployment_v1" "warm_pool" {
  for_each = local.warm_pool_slots

  metadata {
    name      = "warm-pool-${each.key}"
    namespace = kubernetes_namespace_v1.warm_pool[0].metadata[0].name
    labels = {
      "app.kubernetes.io/name" = "warm-pool"
      "node-pool"              = each.key
    }
  }

  # Placeholders churn constantly by design; don't block applies on rollout.
  wait_for_rollout = false

  spec {
    replicas = each.value

    selector {
      match_labels = {
        "app.kubernetes.io/name" = "warm-pool"
        "node-pool"              = each.key
      }
    }

    template {
      metadata {
        labels = {
          "app.kubernetes.io/name" = "warm-pool"
          "node-pool"              = each.key
        }
      }

      spec {
        priority_class_name              = kubernetes_priority_class_v1.warm_pool[0].metadata[0].name
        termination_grace_period_seconds = 0
        automount_service_account_token  = false

        # Hold pod slots without holding VPC IPs. Otherwise the pod that
        # preempts a placeholder has to wait out the CNI's IP cooldown
        # ("failed to assign an IP address to container", ~15s), and the
        # placeholders use up subnet IPs. pause binds no ports.
        host_network = true

        node_selector = {
          "karpenter.sh/nodepool" = each.key
        }

        # Covers both the challs (scaler) and pwn-challs (pwn-scaler) taints;
        # the nodeSelector above decides which pool a placeholder lands in.
        toleration {
          key      = "cluster.ctfpilot.com/node"
          operator = "Exists"
        }

        container {
          name  = "pause"
          image = "registry.k8s.io/pause:3.10"

          # Match instanced challenge pods so Karpenter sizes nodes the same way.
          resources {
            requests = {
              cpu    = "10m"
              memory = "32Mi"
            }
            limits = {
              cpu    = "10m"
              memory = "32Mi"
            }
          }
        }
      }
    }
  }
}
