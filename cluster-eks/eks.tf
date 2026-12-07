# ---------------------------------------------------------------------------
# VPC
# ---------------------------------------------------------------------------
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = var.eks_cluster_name
  cidr = "10.0.0.0/16"

  azs             = var.aws_availability_zones
  private_subnets = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  public_subnets  = ["10.0.101.0/24", "10.0.102.0/24", "10.0.103.0/24"]

  enable_nat_gateway   = true
  single_nat_gateway   = false
  enable_dns_hostnames = true

  # Auto Mode discovers subnets via these tags
  public_subnet_tags = {
    "kubernetes.io/role/elb" = 1
  }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = 1
  }

  tags = {
    "kubernetes.io/cluster/${var.eks_cluster_name}" = "shared"
    ManagedBy                                       = "terraform"
    Project                                         = "ctfp"
  }
}

# ---------------------------------------------------------------------------
# EKS cluster — Auto Mode
# ---------------------------------------------------------------------------
data "aws_caller_identity" "current" {}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = var.eks_cluster_name
  kubernetes_version = var.eks_cluster_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  endpoint_public_access                   = true
  enable_irsa                              = true
  enable_cluster_creator_admin_permissions = true

  # Auto Mode — AWS manages nodes, scaling, and load balancing
  compute_config = {
    enabled    = true
    node_pools = ["system"]
  }

  # Auto Mode includes its own ELB controller; kube-proxy is not needed
  addons = {
    coredns = { most_recent = true }
    vpc-cni = {
      most_recent = true
      # EKS Auto Mode only enforces NetworkPolicies when the network policy controller is enabled
      # through the kube-system/amazon-vpc-cni ConfigMap, which this addon owns. Without it, the
      # egress block on challenge namespaces (tf-modules/kubectf/networkpolicy.tf) is not enforced,
      # and challenge containers can reach in-cluster services and the instance metadata service.
      # https://docs.aws.amazon.com/eks/latest/userguide/auto-net-pol.html
      configuration_values = jsonencode({
        enableNetworkPolicy = var.eks_enforce_network_policies ? "true" : "false"
      })
    }
  }

  tags = {
    ManagedBy = "terraform"
    Project   = "ctfp"
  }
}

# ---------------------------------------------------------------------------
# cert-manager IRSA — DNS-01 solver via Route 53
# ---------------------------------------------------------------------------
data "aws_route53_zone" "cert_manager_zones" {
  for_each     = toset([var.route53_zone_management, var.route53_zone_platform, var.route53_zone_ctf])
  name         = each.key
  private_zone = false
}

module "cert_manager_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts"
  version = "~> 6.0"

  name                          = "${var.eks_cluster_name}-cert-manager"
  attach_cert_manager_policy    = true
  cert_manager_hosted_zone_arns = [for z in data.aws_route53_zone.cert_manager_zones : z.arn]

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["cert-manager:cert-manager"]
    }
  }
}
