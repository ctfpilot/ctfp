# ------------------------
# Route 53 DNS
# ------------------------
variable "route53_zone_management" {
  type        = string
  description = "Route 53 hosted zone name for management services (e.g. 'mgmt.example.com')"
}

variable "route53_zone_platform" {
  type        = string
  description = "Route 53 hosted zone name for the CTFd platform (e.g. 'ctf.example.com')"
}

variable "route53_zone_ctf" {
  type        = string
  description = "Route 53 hosted zone name for CTF challenges (e.g. 'challs.example.com')"
}

# ------------------------
# AWS / EKS
# ------------------------
variable "aws_region" {
  type        = string
  default     = "eu-west-1"
  description = "AWS region to deploy the EKS cluster in"
}

variable "aws_availability_zones" {
  type        = list(string)
  default     = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
  description = "Availability zones to distribute nodes across. Should match the aws_region."
}

variable "eks_cluster_name" {
  type        = string
  default     = "ctfp"
  description = "Name of the EKS cluster"
}

variable "eks_enforce_network_policies" {
  type        = bool
  default     = true
  description = "Enforce Kubernetes NetworkPolicies (EKS Auto Mode network policy controller). Required for the egress block on challenge namespaces, which keeps challenge containers away from in-cluster services and the instance metadata service."
}

variable "eks_cluster_version" {
  type        = string
  default     = "1.36"
  description = "Kubernetes version for the EKS cluster"
}
