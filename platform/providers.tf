# ----------------------
# Terraform Configuration
# ----------------------

terraform {
  required_version = ">= 1.9.5"

  backend "s3" {}

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0"
    }

    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 2.32.0"
    }

    kubectl = {
      source  = "alekc/kubectl"
      version = ">= 2.0.2"
    }

    htpasswd = {
      source = "loafoe/htpasswd"
    }

    http = {
      source = "hashicorp/http"
    }

    restapi = {
      source  = "Mastercard/restapi"
      version = "2.0.1"
    }
  }
}

# ----------------------
# Providers
# ----------------------

# Configure the REST API provider for CTFd Manager
provider "restapi" {
  uri = "https://themikkel.dk"

  headers = {
    "Authorization" = "Bearer ${var.ctfd_manager_password}"
    "Content-Type"  = "application/json"
  }

  write_returns_object = true

  create_method  = "GET"
  update_method  = null
  destroy_method = null
}

data "aws_eks_cluster" "this" {
  count = var.eks_cluster_name != "" ? 1 : 0
  name  = var.eks_cluster_name
}

locals {
  use_eks = var.eks_cluster_name != ""

  kube_host = local.use_eks ? data.aws_eks_cluster.this[0].endpoint : yamldecode(base64decode(var.kubeconfig)).clusters[0].cluster.server
  kube_ca   = local.use_eks ? base64decode(data.aws_eks_cluster.this[0].certificate_authority[0].data) : base64decode(yamldecode(base64decode(var.kubeconfig)).clusters[0].cluster["certificate-authority-data"])

  hetzner_user = local.use_eks ? null : yamldecode(base64decode(var.kubeconfig)).users[0].user
  kube_cert    = local.use_eks ? null : base64decode(try(local.hetzner_user["client-certificate-data"], ""))
  kube_key     = local.use_eks ? null : base64decode(try(local.hetzner_user["client-key-data"], ""))

  dns_management = var.cluster_dns_management != "" ? var.cluster_dns_management : var.route53_zone_management
  dns_platform   = var.cluster_dns_platform != "" ? var.cluster_dns_platform : var.route53_zone_platform

  env_branch = var.environment == "prod" ? "main" : "develop"
}

# The AWS provider is only used on the EKS path (eks_cluster_name set). On other providers it is
# configured with placeholder values and all validation skipped, so no AWS credentials are needed.
provider "aws" {
  region                      = local.use_eks ? var.aws_region : "us-east-1"
  access_key                  = local.use_eks ? null : "unused"
  secret_key                  = local.use_eks ? null : "unused"
  skip_credentials_validation = !local.use_eks
  skip_requesting_account_id  = !local.use_eks
  skip_metadata_api_check     = !local.use_eks
}

provider "kubernetes" {
  host                   = local.kube_host
  cluster_ca_certificate = local.kube_ca
  client_certificate     = local.kube_cert
  client_key             = local.kube_key

  dynamic "exec" {
    for_each = local.use_eks ? [1] : []
    content {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", var.eks_cluster_name, "--region", var.aws_region]
    }
  }
}

provider "kubectl" {
  load_config_file       = false
  host                   = local.kube_host
  cluster_ca_certificate = local.kube_ca
  client_certificate     = local.kube_cert
  client_key             = local.kube_key

  dynamic "exec" {
    for_each = local.use_eks ? [1] : []
    content {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", var.eks_cluster_name, "--region", var.aws_region]
    }
  }
}
