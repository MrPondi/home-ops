locals {
  # Object locking can only be enabled when a bucket is created.
  locked_buckets = toset(["db-backups"])
}

resource "minio_s3_bucket" "this" {
  for_each = var.minio_buckets

  bucket         = each.key
  object_locking = contains(local.locked_buckets, each.key)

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

resource "minio_s3_bucket_versioning" "locked" {
  for_each = local.locked_buckets

  bucket = minio_s3_bucket.this[each.key].bucket

  versioning_configuration {
    status = "Enabled"
  }
}

resource "minio_s3_bucket_retention" "locked" {
  for_each = local.locked_buckets

  bucket          = minio_s3_bucket.this[each.key].bucket
  mode            = "GOVERNANCE"
  unit            = "DAYS"
  validity_period = 30
}

resource "minio_ilm_policy" "locked" {
  for_each = local.locked_buckets

  bucket = minio_s3_bucket.this[each.key].bucket

  rule {
    id                           = "expire-noncurrent"
    expired_object_delete_marker = true

    noncurrent_expiration {
      days = "1d"
    }
  }
}
