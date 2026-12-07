locals {
  traefik_min_replicas = var.traefik_min_replicas != null ? var.traefik_min_replicas : var.deployment_type == "single-node" ? 1 : 3
  traefik_max_replicas = var.traefik_max_replicas != null ? var.traefik_max_replicas : var.deployment_type == "single-node" ? 10 : 25
}

resource "kubernetes_service" "traefik_dashboard" {
  metadata {
    name      = "traefik-dashboard"
    namespace = var.traefik_namespace
    labels = {
      app     = "traefik"
      release = "traefik"
      role    = "dashboard"
    }
  }

  spec {
    selector = {
      "app.kubernetes.io/name" = "traefik"
    }

    port {
      name        = "dashboard"
      port        = 8080
      target_port = 8080
    }
  }
}

resource "kubernetes_ingress_v1" "traefik-dashboard-ingress" {
  metadata {
    name      = "traefik-dashboard-ingress"
    namespace = var.traefik_namespace

    # Basic auth
    annotations = {
      "cert-manager.io/cluster-issuer"                   = module.cert_manager.cluster_issuer_name
      "ingress.kubernetes.io/auth-realm"                 = "traefik"
      "ingress.kubernetes.io/auth-type"                  = "basic"
      "ingress.kubernetes.io/auth-secret"                = kubernetes_secret.traefik_basic_auth.metadata.0.name
      "traefik.ingress.kubernetes.io/router.middlewares" = "${var.traefik_namespace}-${kubernetes_secret.traefik_basic_auth.metadata.0.name}@kubernetescrd,errors-errors@kubernetescrd"
    }
  }

  spec {
    default_backend {
      service {
        name = "traefik-dashboard"
        port {
          number = 8080
        }
      }
    }

    rule {
      host = "traefik.${local.dns_management}"
      http {
        path {
          backend {
            service {
              name = "traefik-dashboard"
              port {
                number = 8080
              }
            }
          }
        }
      }
    }

    tls {
      hosts = [
        "traefik.${local.dns_management}"
      ]
      secret_name = "traefik-dashboard-tls-cert"
    }
  }

  depends_on = [
    kubernetes_secret.traefik_basic_auth,
    kubernetes_service.traefik_dashboard
  ]
}

resource "kubernetes_service" "traefik_metrics" {
  metadata {
    name      = "traefik-metrics"
    namespace = var.traefik_namespace
    labels = {
      app     = "traefik"
      role    = "metrics"
      release = "prometheus"
    }
  }

  spec {
    selector = {
      "app.kubernetes.io/name" = "traefik"
    }

    port {
      name        = "metrics"
      port        = 9100
      target_port = 9100
    }
  }
}



resource "kubernetes_namespace" "traefik" {
  # On EKS path: create the namespace explicitly so the configmap can be created
  # before the Traefik helm_release runs (which mounts the configmap).
  # On Hetzner: k3s pre-creates the traefik namespace.
  count = local.use_eks ? 1 : 0
  metadata {
    name = var.traefik_namespace
  }
}

resource "kubernetes_config_map_v1" "ctfd_filebeat_config" {
  metadata {
    name      = "ctfd-filebeat-config"
    namespace = var.traefik_namespace
  }

  data = {
    "filebeat.yml" = <<-EOF
      filebeat.inputs:
      - type: filestream
        id: traefik-access-logs
        paths:
          - /var/log/traefik/*.log
        processors:
        - add_fields:
            target: ''
            fields:
              cluster_dns: "${local.dns_management}"
        - decode_json_fields:
            fields: ["message"]
            process_array: false
            max_depth: 1
            target: "traefik"
            overwrite_keys: false
        - drop_fields:
            fields: ["ecs.version"]

      %{~if local.filebeat_enabled}
      output.elasticsearch:
        hosts: ["https://${var.filebeat_elasticsearch_host}:443"]
        username: "${var.filebeat_elasticsearch_username}"
        password: "${var.filebeat_elasticsearch_password}"
        protocol: https
        ssl.verification_mode: "full"
        index: filebeat-${var.environment}-access

      setup:
        template:
          name: "filebeat-${var.environment}-access"
          pattern: "filebeat-${var.environment}-access*"
          overwrite: false
        ilm:
          enabled: true
          policy_name: "filebeat"
      %{~else}
      # Filebeat has no "null" output, so drop the events when no Elasticsearch host is set
      output.discard:
        enabled: true
      %{~endif}
    EOF
  }

  depends_on = [kubernetes_namespace.traefik]
}

# EKS path: deploy Traefik via helm (k3s/Hetzner path has Traefik pre-installed, configured via HelmChartConfig below)
resource "helm_release" "traefik" {
  count = local.use_eks ? 1 : 0

  name             = "traefik"
  repository       = "https://traefik.github.io/charts"
  chart            = "traefik"
  version          = var.traefik_chart_version
  namespace        = var.traefik_namespace
  create_namespace = false
  wait             = true
  timeout          = 600

  values = concat([
    <<-EOF
      autoscaling:
        enabled: true
        minReplicas: ${local.traefik_min_replicas}
        maxReplicas: ${local.traefik_max_replicas}
      resources:
        requests:
          cpu: "500m"
          memory: "100Mi"
        limits:
          cpu: "2000m"
          memory: "1Gi"
      logs:
        access:
          enabled: true
          format: json
          filePath: "/var/log/traefik/access.log"
          bufferingSize: 1000
          fields:
            headers:
              defaultmode: keep
              names:
                Accept: drop
                Connection: drop
                Authorization: redact
      env:
        - name: TZ
          value: "UTC"
      service:
        annotations:
          service.beta.kubernetes.io/aws-load-balancer-type: "external"
          service.beta.kubernetes.io/aws-load-balancer-nlb-target-type: "ip"
          service.beta.kubernetes.io/aws-load-balancer-scheme: "internet-facing"
      deployment:
        additionalVolumes:
          - name: logs
          - name: ctfd-filebeat-config
            configMap:
              name: ctfd-filebeat-config
          - name: filebeat-data
            emptyDir: {}
      additionalVolumeMounts:
        - name: logs
          mountPath: /var/log/traefik
    EOF
    ],
    # Ship the access logs to Elasticsearch through a filebeat sidecar, same as the k3s Traefik on the Hetzner path
    local.filebeat_enabled ? [yamlencode({
      deployment = {
        initContainers = [{
          name    = "fix-permissions"
          image   = "busybox:latest"
          command = ["sh", "-c", "mkdir -p /usr/share/filebeat/data"]
          volumeMounts = [{
            name      = "filebeat-data"
            mountPath = "/usr/share/filebeat/data"
          }]
        }]
        additionalContainers = [{
          name            = "traefik-stream-accesslog"
          image           = var.image_filebeat
          imagePullPolicy = "Always"
          volumeMounts = [
            { name = "logs", mountPath = "/var/log/traefik" },
            { name = "ctfd-filebeat-config", mountPath = "/usr/share/filebeat/filebeat.yml", subPath = "filebeat.yml" },
            { name = "filebeat-data", mountPath = "/usr/share/filebeat/data" },
          ]
          resources = {
            requests = { cpu = "10m", memory = "56M" }
            limits   = { cpu = "100m", memory = "256M" }
          }
        }]
      }
    })] : []
  )

  depends_on = [kubernetes_config_map_v1.ctfd_filebeat_config]
}

# Hetzner path: amend the k3s built-in Traefik Helm chart via HelmChartConfig
resource "kubernetes_manifest" "traefik-additional-config" {
  count = local.use_eks ? 0 : 1

  manifest = {
    apiVersion = "helm.cattle.io/v1"
    kind       = "HelmChartConfig"
    metadata = {
      name      = "traefik"
      namespace = "kube-system"
    }

    # This amends the Helm chart for the traefik ingress controller which is included with k3s.
    # https://github.com/traefik/traefik-helm-chart/blob/master/traefik/values.yaml
    spec = {
      valuesContent = <<-EOF
        autoscaling:
          enabled: true
          minReplicas: ${local.traefik_min_replicas}
          maxReplicas: ${local.traefik_max_replicas}
        resources:
          requests:
            cpu: "500m"
            memory: "100Mi"
          limits:
            cpu: "2000m"
            memory: "1Gi"
        tolerations:
          - key: "cluster.ctfpilot.com/node"
            value: "scaler"
            effect: "PreferNoSchedule"
        accessLog:
          enabled: true
          format: json
          filePath: "/var/log/traefik/access.log"
          bufferingSize: 1000
          fields:
            headers:
              defaultmode: keep
              names:
                Accept: drop
                Connection: drop
                Authorization: redact
        env:
        - name: TZ
          value: "Europe/Copenhagen"
        deployment:
          initContainers:
          - name: fix-permissions
            image: busybox:latest
            command: ["sh", "-c", "mkdir -p /usr/share/filebeat/data"]
            volumeMounts:
            - name: filebeat-data
              mountPath: /usr/share/filebeat/data
          additionalContainers:
          - image: ${var.image_filebeat}
            imagePullPolicy: Always
            name: traefik-stream-accesslog
            volumeMounts:
            - name: logs
              mountPath: /var/log/traefik
            - name: ctfd-filebeat-config
              mountPath: /usr/share/filebeat/filebeat.yml
              subPath: filebeat.yml
            - name: filebeat-data
              mountPath: /usr/share/filebeat/data
            resources:
              requests:
                cpu: "10m"
                memory: "56M"
              limits:
                cpu: "100m"
                memory: "256M"
          additionalVolumes:
          - name: logs
          - name: ctfd-filebeat-config
            configMap:
              name: ctfd-filebeat-config
          - name: filebeat-data
            emptyDir: {}
        additionalVolumeMounts:
        - name: logs
          mountPath: /var/log/traefik
        hub:
          redis:
            cluster: true
            endpoints: redis-cluster-leaders:6379
            password: ${var.traefik_redis_password}
      EOF
    }
  }

  depends_on = [
    kubernetes_config_map_v1.ctfd_filebeat_config
  ]
}
