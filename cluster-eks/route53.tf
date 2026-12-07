# ---------------------------------------------------------------------------
# Route 53 zone lookups — used by cert-manager IRSA in eks.tf
# ---------------------------------------------------------------------------
data "aws_route53_zone" "management" {
  name         = var.route53_zone_management
  private_zone = false
}

data "aws_route53_zone" "platform" {
  name         = var.route53_zone_platform
  private_zone = false
}

data "aws_route53_zone" "ctf" {
  name         = var.route53_zone_ctf
  private_zone = false
}
