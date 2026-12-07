resource "kubernetes_namespace_v1" "descheduler" {
  metadata {
    name = "descheduler"
  }
}

resource "helm_release" "descheduler" {
  name       = "descheduler"
  repository = "https://kubernetes-sigs.github.io/descheduler/"
  chart      = "descheduler"
  version    = var.descheduler_version

  namespace        = kubernetes_namespace_v1.descheduler.metadata.0.name
  create_namespace = false

  values = [
    yamlencode({
      serviceMonitor = {
        enabled   = true
        namespace = "prometheus"
      }

      # Chart default policy, plus a DefaultEvictor labelSelector so instanced
      # challenge pods are never evicted (that restarts a player's instance).
      # The whole profile is repeated because Helm replaces lists, not merges.
      deschedulerPolicy = {
        profiles = [{
          name = "default"
          pluginConfig = [
            {
              name = "DefaultEvictor"
              args = {
                podProtections = {
                  defaultDisabled = ["PodsWithLocalStorage"]
                  extraEnabled    = ["PodsWithPVC"]
                }
                labelSelector = {
                  matchExpressions = [{
                    key      = "ctfpilot.com/component"
                    operator = "NotIn"
                    values   = ["instanced-challenge"]
                  }]
                }
              }
            },
            { name = "RemoveDuplicates" },
            {
              name = "RemovePodsHavingTooManyRestarts"
              args = {
                podRestartThreshold     = 100
                includingInitContainers = true
              }
            },
            {
              name = "RemovePodsViolatingNodeAffinity"
              args = {
                nodeAffinityType = ["requiredDuringSchedulingIgnoredDuringExecution"]
              }
            },
            { name = "RemovePodsViolatingNodeTaints" },
            { name = "RemovePodsViolatingInterPodAntiAffinity" },
            { name = "RemovePodsViolatingTopologySpreadConstraint" },
            {
              name = "LowNodeUtilization"
              args = {
                thresholds       = { cpu = 20, memory = 20, pods = 20 }
                targetThresholds = { cpu = 50, memory = 50, pods = 50 }
              }
            },
          ]
          plugins = {
            balance = {
              enabled = ["RemoveDuplicates", "RemovePodsViolatingTopologySpreadConstraint", "LowNodeUtilization"]
            }
            deschedule = {
              enabled = ["RemovePodsHavingTooManyRestarts", "RemovePodsViolatingNodeTaints", "RemovePodsViolatingNodeAffinity", "RemovePodsViolatingInterPodAntiAffinity"]
            }
          }
        }]
      }
    })
  ]
}
