# Temporary: these resources gained a `count`, and without these blocks existing deployments
# would destroy and recreate them. Remove once all deployments have applied this change.

# Filebeat is optional (disabled when filebeat_elasticsearch_host is empty)
moved {
  from = kubernetes_namespace.logging-namespace
  to   = kubernetes_namespace.logging-namespace[0]
}

moved {
  from = kubernetes_secret.es_credentials
  to   = kubernetes_secret.es_credentials[0]
}

moved {
  from = kubernetes_service_account.filebeat_service_account
  to   = kubernetes_service_account.filebeat_service_account[0]
}

moved {
  from = kubernetes_cluster_role_v1.filebeat_cluster_role
  to   = kubernetes_cluster_role_v1.filebeat_cluster_role[0]
}

moved {
  from = kubernetes_cluster_role_binding_v1.filebeat_cluster_role_binding
  to   = kubernetes_cluster_role_binding_v1.filebeat_cluster_role_binding[0]
}

moved {
  from = kubernetes_config_map.filebeat_config
  to   = kubernetes_config_map.filebeat_config[0]
}

moved {
  from = kubernetes_daemonset.filebeat_daemonset
  to   = kubernetes_daemonset.filebeat_daemonset[0]
}

# Cloudflare is not used on EKS (Route 53 instead)
moved {
  from = kubernetes_secret.cloudflare_api_key_secret
  to   = kubernetes_secret.cloudflare_api_key_secret[0]
}

# k3s-only Traefik configuration
moved {
  from = kubernetes_manifest.traefik-additional-config
  to   = kubernetes_manifest.traefik-additional-config[0]
}
