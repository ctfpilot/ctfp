output "kubeconfig" {
  description = "Base64-encoded kubeconfig for the EKS cluster. Written to kube-config/ by ctfp.py after deploy."
  sensitive   = true
  value = yamlencode({
    apiVersion = "v1"
    kind       = "Config"
    clusters = [{
      name = module.eks.cluster_name
      cluster = {
        server                     = module.eks.cluster_endpoint
        certificate-authority-data = module.eks.cluster_certificate_authority_data
      }
    }]
    users = [{
      name = module.eks.cluster_name
      user = {
        exec = {
          apiVersion = "client.authentication.k8s.io/v1beta1"
          command    = "aws"
          args       = ["eks", "get-token", "--cluster-name", module.eks.cluster_name, "--region", var.aws_region]
        }
      }
    }]
    # Context is named "k3s" to match the Hetzner kubeconfig, as kubectl.sh selects it by name
    contexts = [{
      name = "k3s"
      context = {
        cluster = module.eks.cluster_name
        user    = module.eks.cluster_name
      }
    }]
    current-context = "k3s"
  })
}

output "cert_manager_role_arn" {
  description = "IAM role ARN for cert-manager to solve Route 53 DNS-01 challenges. Pass to ops as cert_manager_route53_role_arn."
  value       = module.cert_manager_irsa.arn
}

output "route53_zone_id_management" {
  description = "Route 53 hosted zone ID for the management zone."
  value       = data.aws_route53_zone.management.zone_id
}

output "route53_zone_id_platform" {
  description = "Route 53 hosted zone ID for the platform zone."
  value       = data.aws_route53_zone.platform.zone_id
}

output "route53_zone_id_ctf" {
  description = "Route 53 hosted zone ID for the CTF zone."
  value       = data.aws_route53_zone.ctf.zone_id
}

output "s3_bucket" {
  description = "S3 bucket name for MariaDB backups and CTFd file storage."
  value       = aws_s3_bucket.ctfp.bucket
}

output "s3_region" {
  description = "AWS region of the S3 bucket."
  value       = var.aws_region
}

output "s3_access_key" {
  description = "IAM access key ID for S3 access."
  value       = aws_iam_access_key.ctfp_s3.id
  sensitive   = true
}

output "s3_secret_key" {
  description = "IAM secret access key for S3 access."
  value       = aws_iam_access_key.ctfp_s3.secret
  sensitive   = true
}
