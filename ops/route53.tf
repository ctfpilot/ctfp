# ---------------------------------------------------------------------------
# Route 53 DNS records — EKS path only (eks_cluster_name must be set)
# The NLB is provisioned by EKS Auto Mode when Traefik deploys.
# ---------------------------------------------------------------------------

data "aws_lb" "ingress" {
  count = var.eks_cluster_name != "" ? 1 : 0

  # EKS Auto Mode uses these tags (standard EKS with in-tree controller uses
  # kubernetes.io/cluster/<name> = owned + kubernetes.io/service-name)
  tags = {
    "service.eks.amazonaws.com/stack" = "${var.traefik_namespace}/traefik"
  }
}

data "aws_route53_zone" "management" {
  count        = var.eks_cluster_name != "" ? 1 : 0
  name         = var.route53_zone_management
  private_zone = false
}

data "aws_route53_zone" "platform" {
  count        = var.eks_cluster_name != "" ? 1 : 0
  name         = var.route53_zone_platform
  private_zone = false
}

data "aws_route53_zone" "ctf" {
  count        = var.eks_cluster_name != "" ? 1 : 0
  name         = var.route53_zone_ctf
  private_zone = false
}

# Apex records must be ALIAS (CNAME at zone apex is not permitted by DNS spec)
resource "aws_route53_record" "management" {
  count   = var.eks_cluster_name != "" ? 1 : 0
  zone_id = data.aws_route53_zone.management[0].zone_id
  name    = var.route53_zone_management
  type    = "A"

  alias {
    name                   = data.aws_lb.ingress[0].dns_name
    zone_id                = data.aws_lb.ingress[0].zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "wildcard_management" {
  count   = var.eks_cluster_name != "" ? 1 : 0
  zone_id = data.aws_route53_zone.management[0].zone_id
  name    = "*.${var.route53_zone_management}"
  type    = "CNAME"
  ttl     = 60
  records = [data.aws_lb.ingress[0].dns_name]
}

resource "aws_route53_record" "platform" {
  count   = var.eks_cluster_name != "" ? 1 : 0
  zone_id = data.aws_route53_zone.platform[0].zone_id
  name    = var.route53_zone_platform
  type    = "A"

  alias {
    name                   = data.aws_lb.ingress[0].dns_name
    zone_id                = data.aws_lb.ingress[0].zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "wildcard_platform" {
  count   = var.eks_cluster_name != "" ? 1 : 0
  zone_id = data.aws_route53_zone.platform[0].zone_id
  name    = "*.${var.route53_zone_platform}"
  type    = "CNAME"
  ttl     = 60
  records = [data.aws_lb.ingress[0].dns_name]
}

resource "aws_route53_record" "ctf" {
  count   = var.eks_cluster_name != "" ? 1 : 0
  zone_id = data.aws_route53_zone.ctf[0].zone_id
  name    = var.route53_zone_ctf
  type    = "A"

  alias {
    name                   = data.aws_lb.ingress[0].dns_name
    zone_id                = data.aws_lb.ingress[0].zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "wildcard_ctf" {
  count   = var.eks_cluster_name != "" ? 1 : 0
  zone_id = data.aws_route53_zone.ctf[0].zone_id
  name    = "*.${var.route53_zone_ctf}"
  type    = "CNAME"
  ttl     = 60
  records = [data.aws_lb.ingress[0].dns_name]
}
