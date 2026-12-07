# ------------------------
# Variables
# ------------------------
variable "deployment_type" {
  description = "Deployment type represents the type of deployment to be used for the platform. It defines how many replicas of each service is deployed. It does not affect node deployment."
  type        = string
  default     = "standard"

  validation {
    condition     = contains(["standard", "single-node", "ha"], var.deployment_type)
    error_message = "Invalid deployment type. Valid options are: 'standard', 'single-node', 'ha'."
  }
}

variable "kubeconfig" {
  type        = string
  description = "Base64 encoded kubeconfig file"
  sensitive   = true
}

variable "environment" {
  type        = string
  description = "Deployment environment name for the CTF (i.e. prod, staging, dev, test)"
  default     = "test"
}

variable "eks_cluster_name" {
  type        = string
  description = "Name of the EKS cluster — used for NodePool subnet/SG selectors. Leave empty when not using AWS."
  default     = ""
}

variable "eks_warm_pool_slots" {
  type        = map(number)
  description = "Free pod slots to keep warm per EKS NodePool, e.g. { challs = 39, \"pwn-challs\" = 6 }. Each t4g.medium challs node fits 13 challenge pods. Empty disables the warm pool."
  default     = {}
}

variable "email" {
  description = "Email to use for the ACME certificate"
}

variable "cloudflare_api_token" {
  sensitive   = true
  type        = string
  default     = ""
  description = "Cloudflare API Token (Hetzner path only). Leave empty when using AWS/Route 53."
}

variable "cloudflare_dns_management" {
  type        = string
  default     = ""
  description = "Cloudflare zone for management DNS (Hetzner path only). Leave empty when using AWS/Route 53."
}

variable "cloudflare_dns_platform" {
  type        = string
  default     = ""
  description = "Cloudflare zone for platform DNS (Hetzner path only). Leave empty when using AWS/Route 53."
}

variable "cloudflare_dns_ctf" {
  type        = string
  default     = ""
  description = "Cloudflare zone for CTF DNS (Hetzner path only). Leave empty when using AWS/Route 53."
}

variable "cluster_dns_management" {
  type        = string
  default     = ""
  description = "The specific domain name to use for the DNS records for the management part of the cluster. Must be the TLD or subdomain of `cloudflare_dns_management`"
}

variable "cluster_dns_platform" {
  type        = string
  default     = ""
  description = "The specific domain name to use for the DNS records for the platform part of the cluster. Must be the TLD or subdomain of `cloudflare_dns_platform`"
}

variable "cluster_dns_ctf" {
  type        = string
  default     = ""
  description = "The specific domain name to use for the DNS records for the CTF part of the cluster. Must be the TLD or subdomain of `cloudflare_dns_ctf`"
}

variable "traefik_namespace" {
  type        = string
  default     = "traefik"
  description = "The Kubernetes namespace where Traefik is deployed"
}

variable "traefik_basic_auth" {
  type = map(string)
  default = {
    "user"     = "admin"
    "password" = "admin"
  }
  sensitive   = true
  description = "Username and password for basic auth. Format: { user = \"username\", password = \"password\" }"
}

variable "traefik_redis_password" {
  description = "Password for the Traefik Redis backend"
  type        = string
  sensitive   = true
}

variable "traefik_min_replicas" {
  nullable    = true
  description = "Minimum number of Traefik replicas. If not specified, it will be set to 1 (single-node) or 3 (standard/ha) based on the deployment type."
  type        = number
  default     = null
}

variable "traefik_max_replicas" {
  nullable    = true
  description = "Maximum number of Traefik replicas. If not specified, it will be set to 10 (single-node) or 25 (standard/ha) based on the deployment type."
  type        = number
  default     = null
}

variable "filebeat_elasticsearch_host" {
  type        = string
  nullable    = false
  default     = ""
  description = "The hostname of the Elasticsearch instance for Filebeat to send logs to. Must be a https 443 endpoint. Leave empty to disable Filebeat."
}

variable "filebeat_elasticsearch_username" {
  type        = string
  nullable    = false
  default     = ""
  description = "The username for Elasticsearch authentication."
}

variable "filebeat_elasticsearch_password" {
  type        = string
  nullable    = false
  default     = ""
  sensitive   = true
  description = "The password for Elasticsearch authentication."
}

variable "prometheus_storage_size" {
  type        = string
  default     = "15Gi"
  description = "The size of the persistent volume claim for Prometheus data storage. Format: <size><unit> (e.g., 20Gi, 100Gi)"
}

variable "prometheus_replicas" {
  nullable    = true
  description = "Number of replicas for the Prometheus deployment. If not specified, it will be set to 1 (single-node or standard) or 2 (ha) based on the deployment type."
  type        = number
  default     = null
}

variable "discord_webhook_url" {
  type        = string
  description = "Discord webhook URL for notifications"
  sensitive   = true
  default     = ""
}

variable "ghcr_username" {
  description = "GitHub Container Registry username"
  type        = string
}

variable "ghcr_token" {
  description = "GitHub Container Registry token. This token is used to pull images from the GitHub Container Registry. Only let this token have registry read access"
  type        = string
  sensitive   = true
}

variable "argocd_admin_password" {
  sensitive   = true
  type        = string
  description = "The password for the ArgoCD admin user"
}

variable "argocd_github_secret" {
  sensitive   = true
  type        = string
  description = "The GitHub secret for ArgoCD webhooks - Send webhook to /api/webhook with this secret as the secret header. This is used to trigger ArgoCD to sync the repositories."
}

variable "argocd_redis_ha" {
  nullable    = true
  description = "Whether to enable Redis HA for ArgoCD deployment. If not specified, it will be enabled if the deployment type is 'ha'."
  type        = bool
  default     = null
}

variable "argocd_controller_replicas" {
  nullable    = true
  description = "Number of replicas for the ArgoCD controller deployment. If not specified, it will be set to 1."
  type        = number
  default     = null
}

variable "argocd_server_replicas" {
  nullable    = true
  description = "Number of replicas for the ArgoCD server deployment. If not specified, it will be set to 1 or 2 (ha) based on the deployment type."
  type        = number
  default     = null
}

variable "argocd_repo_server_replicas" {
  nullable    = true
  description = "Number of replicas for the ArgoCD repo server deployment. If not specified, it will be set to 1 or 2 (ha) based on the deployment type."
  type        = number
  default     = null
}

variable "argocd_application_set_replicas" {
  nullable    = true
  description = "Number of replicas for the ArgoCD ApplicationSet controller deployment. If not specified, it will be set to 1 or 2 (ha) based on the deployment type."
  type        = number
  default     = null
}

variable "grafana_admin_password" {
  sensitive   = true
  type        = string
  description = "The password for the Grafana admin user"
}

variable "image_error_fallback" {
  type        = string
  description = "The docker image for the error fallback deployment. See https://github.com/ctfpilot/error-fallback"
  default     = "ghcr.io/ctfpilot/error-fallback:1.2.2"
}

variable "errors_replicas" {
  nullable    = true
  description = "Number of replicas for the error fallback deployment. If not specified, it will be set to 1 (single-node), 2 (standard), or 3 (ha) based on the deployment type."
  type        = number
  default     = null
}

variable "image_filebeat" {
  type        = string
  description = "The docker image for Filebeat"
  default     = "docker.elastic.co/beats/filebeat:8.19.19"
}

# Variables
variable "argocd_version" {
  type        = string
  description = "The version of ArgoCD Helm chart to deploy. More information at https://github.com/argoproj/argo-helm"
  default     = "10.2.1"
}

variable "cert_manager_version" {
  type        = string
  description = "The version of cert-manager Helm chart to deploy. More information at https://github.com/cert-manager/cert-manager"
  default     = "1.20.0"
}

variable "aws_region" {
  type        = string
  default     = ""
  description = "AWS region. Only used on the EKS path for Route 53 record management."
}

variable "route53_zone_management" {
  type        = string
  default     = ""
  description = "Route 53 hosted zone name for management services. Only used on the EKS path."
}

variable "route53_zone_platform" {
  type        = string
  default     = ""
  description = "Route 53 hosted zone name for the CTFd platform. Only used on the EKS path."
}

variable "route53_zone_ctf" {
  type        = string
  default     = ""
  description = "Route 53 hosted zone name for CTF challenges. Only used on the EKS path."
}

variable "traefik_chart_version" {
  type        = string
  description = "The version of the Traefik Helm chart to deploy. Only used on the EKS path, as k3s ships its own Traefik. More information at https://github.com/traefik/traefik-helm-chart"
  default     = "34.4.1"
}

variable "cert_manager_route53_role_arn" {
  type        = string
  default     = ""
  description = "IAM role ARN for cert-manager Route 53 DNS-01 solver (EKS only). Leave empty to use Cloudflare (Hetzner path)."
}

variable "cert_manager_route53_region" {
  type        = string
  default     = ""
  description = "AWS region for Route 53 DNS-01 solver. Only used when cert_manager_route53_role_arn is set. Defaults to aws_region."
}

variable "cert_manager_route53_zone_management" {
  type        = string
  default     = ""
  description = "Route 53 hosted zone ID for the management zone. Only used when cert_manager_route53_role_arn is set."
}

variable "cert_manager_route53_zone_platform" {
  type        = string
  default     = ""
  description = "Route 53 hosted zone ID for the platform zone. Only used when cert_manager_route53_role_arn is set."
}

variable "cert_manager_route53_zone_ctf" {
  type        = string
  default     = ""
  description = "Route 53 hosted zone ID for the CTF zone. Only used when cert_manager_route53_role_arn is set."
}

variable "descheduler_version" {
  type        = string
  description = "The version of descheduler Helm chart to deploy. More information at https://github.com/kubernetes-sigs/descheduler"
  default     = "0.36.0"
}

variable "mariadb_operator_version" {
  type        = string
  description = "The version of the MariaDB Operator Helm chart to deploy. More information at https://github.com/mariadb-operator/mariadb-operator"
  default     = "26.6.0"
}

variable "kube_prometheus_stack_version" {
  type        = string
  description = "The version of the kube-prometheus-stack Helm chart to deploy. More information at https://github.com/prometheus-community/helm-charts/"
  default     = "87.21.0"
}

variable "redis_operator_version" {
  type        = string
  description = "The version of the Redis Operator Helm chart to deploy. More information at https://github.com/OT-CONTAINER-KIT/redis-operator"
  default     = "0.25.0"
}

variable "default_web_replicas" {
  nullable    = true
  description = "Number of replicas for the default web deployment. If not specified, it will be set to 1 (single-node), 2 (standard), or 3 (ha) based on the deployment type."
  type        = number
  default     = null
}
