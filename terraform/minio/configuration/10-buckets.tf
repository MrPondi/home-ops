resource "minio_s3_bucket" "this" {
  for_each = var.minio_buckets

  bucket = each.key

  lifecycle {
    prevent_destroy = true
  }
}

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
