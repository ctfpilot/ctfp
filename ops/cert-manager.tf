resource "kubernetes_namespace_v1" "cert_manager" {
  metadata {
    name = "cert-manager"
  }
}

locals {
  # Route 53 DNS-01 solver is used when cert_manager_route53_role_arn is set (EKS path),
  # otherwise the Cloudflare DNS-01 solver is used (Hetzner path).
  cert_manager_use_route53    = var.cert_manager_route53_role_arn != ""
  cert_manager_route53_region = var.cert_manager_route53_region != "" ? var.cert_manager_route53_region : var.aws_region

  # ----------------------
  # Cloudflare solvers (Hetzner path)
  # ----------------------
  cert_manager_cloudflare_dns01 = local.cert_manager_use_route53 ? null : {
    cloudflare = {
      email = var.email
      apiTokenSecretRef = {
        name = kubernetes_secret.cloudflare_api_key_secret[0].metadata.0.name
        key  = "API"
      }
    }
  }

  cert_manager_cloudflare_solvers = local.cert_manager_use_route53 ? [] : [
    {
      dns01    = local.cert_manager_cloudflare_dns01
      selector = { dnsZones = [var.cloudflare_dns_management] }
    },
    var.cloudflare_dns_platform != var.cloudflare_dns_management ? {
      dns01    = local.cert_manager_cloudflare_dns01
      selector = { dnsZones = [var.cloudflare_dns_platform] }
    } : null,
    var.cloudflare_dns_ctf != var.cloudflare_dns_platform ? {
      dns01    = local.cert_manager_cloudflare_dns01
      selector = { dnsZones = [var.cloudflare_dns_ctf] }
    } : null,
  ]

  # ----------------------
  # Route 53 solvers (EKS path)
  # ----------------------
  cert_manager_route53_solvers = local.cert_manager_use_route53 ? [
    {
      dns01 = {
        route53 = {
          region       = local.cert_manager_route53_region
          hostedZoneID = var.cert_manager_route53_zone_management
        }
      }
      selector = { dnsZones = [local.dns_management] }
    },
    {
      dns01 = {
        route53 = {
          region       = local.cert_manager_route53_region
          hostedZoneID = var.cert_manager_route53_zone_ctf
        }
      }
      selector = { dnsZones = [local.dns_ctf] }
    },
    {
      dns01 = {
        route53 = {
          region       = local.cert_manager_route53_region
          hostedZoneID = var.cert_manager_route53_zone_platform
        }
      }
      selector = { dnsZones = [local.dns_platform] }
    }
  ] : []

  cert_manager_solvers = concat(local.cert_manager_route53_solvers, local.cert_manager_cloudflare_solvers)
}

module "cert_manager" {
  source  = "terraform-iaac/cert-manager/kubernetes"
  version = "3.2.1"

  cluster_issuer_email                   = var.email
  cluster_issuer_name                    = "cert-manager-global"
  cluster_issuer_private_key_secret_name = "cert-manager-private-key"
  chart_version                          = var.cert_manager_version

  namespace_name   = kubernetes_namespace_v1.cert_manager.metadata.0.name
  create_namespace = false

  additional_set = concat(
    [
      {
        name  = "replicaCount",
        value = var.deployment_type == "ha" ? 2 : 1
      },
      {
        name  = "webhook.replicaCount",
        value = var.deployment_type == "ha" ? 3 : 1
      },
      {
        name  = "cainjector.replicaCount",
        value = var.deployment_type == "ha" ? 2 : 1
      }
    ],
    # Annotate the cert-manager service account with the IRSA role (EKS only)
    local.cert_manager_use_route53 ? [
      {
        name  = "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
        value = var.cert_manager_route53_role_arn
      }
    ] : []
  )

  solvers = [for solver in local.cert_manager_solvers : solver if solver != null]

  depends_on = [
    kubernetes_namespace_v1.cert_manager,
    kubernetes_secret.cloudflare_api_key_secret
  ]
}

# Cloudflare API token secret — only created on the Hetzner path
resource "kubernetes_secret" "cloudflare_api_key_secret" {
  count = local.cert_manager_use_route53 ? 0 : 1

  metadata {
    name      = "cloudflare-api-key-secret"
    namespace = kubernetes_namespace_v1.cert_manager.metadata.0.name
  }

  data = {
    API = var.cloudflare_api_token
  }

  depends_on = [kubernetes_namespace_v1.cert_manager]
}
