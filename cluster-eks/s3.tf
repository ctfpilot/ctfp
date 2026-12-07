# ---------------------------------------------------------------------------
# S3 bucket for MariaDB backups and CTFd file storage
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "ctfp" {
  bucket = "${var.eks_cluster_name}-ctfp-storage"

  tags = {
    ManagedBy = "terraform"
    Project   = "ctfp"
  }
}

resource "aws_s3_bucket_versioning" "ctfp" {
  bucket = aws_s3_bucket.ctfp.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "ctfp" {
  bucket = aws_s3_bucket.ctfp.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "ctfp" {
  bucket = aws_s3_bucket.ctfp.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ---------------------------------------------------------------------------
# IAM user + access keys with scoped S3 access (used by MariaDB operator
# and CTFd, which don't support IRSA directly)
# ---------------------------------------------------------------------------

resource "aws_iam_user" "ctfp_s3" {
  name = "${var.eks_cluster_name}-s3-user"

  tags = {
    ManagedBy = "terraform"
    Project   = "ctfp"
  }
}

resource "aws_iam_user_policy" "ctfp_s3" {
  name = "${var.eks_cluster_name}-s3-policy"
  user = aws_iam_user.ctfp_s3.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket",
          "s3:GetBucketLocation",
        ]
        Resource = [
          aws_s3_bucket.ctfp.arn,
          "${aws_s3_bucket.ctfp.arn}/*",
        ]
      }
    ]
  })
}

resource "aws_iam_access_key" "ctfp_s3" {
  user = aws_iam_user.ctfp_s3.name
}
