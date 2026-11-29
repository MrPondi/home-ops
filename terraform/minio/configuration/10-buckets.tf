# Buckets on the QNAP MinIO (AIStor), listed in minio-buckets.auto.tfvars. prevent_destroy
# guards against a plan that would drop backups or the Terraform state itself.

resource "minio_s3_bucket" "this" {
  for_each = var.minio_buckets

  bucket = each.key

  lifecycle {
    prevent_destroy = true
  }
}

# Per-bucket policy for authentik (OIDC) logins: the "MinIO Policy" scope mapping returns
# "bucket-<name>" for every bucket entitlement the user holds on the MinIO application.
resource "minio_iam_policy" "bucket" {
  for_each = var.minio_buckets

  name = "bucket-${each.key}"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:*"]
        Resource = ["arn:aws:s3:::${each.key}", "arn:aws:s3:::${each.key}/*"]
      }
    ]
  })
}
