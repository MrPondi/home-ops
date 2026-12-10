terraform {
  required_providers {
    minio = {
      source  = "aminueza/minio"
      version = "3.48.2"
    }
    bitwarden-secrets = {
      source  = "bitwarden/bitwarden-secrets"
      version = "1.0.1"
    }
    sops = {
      source  = "carlpett/sops"
      version = "1.4.1"
    }
  }
}

variable "minio_buckets" {
  description = "MinIO buckets (name => purpose); each gets a \"bucket-<name>\" policy and authentik entitlement."
  default     = {}
  type        = map(string)

  validation {
    condition     = alltrue([for k in keys(var.minio_buckets) : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", k))])
    error_message = "Keys must be valid S3 bucket names."
  }
}
