# Buckets on the QNAP MinIO (AIStor). Shared with terraform/authentik via symlink:
# each bucket also gets a "bucket-<name>" MinIO policy and a matching MinIO entitlement in authentik.
minio_buckets = {
  backups         = "legacy database backups; remove once db-backups holds 30 days"
  db-backups      = "cloudnative-pg/ (barman WAL + base), mariadb/ (physical backups); object lock, governance 30d"
  kopiur          = "kopia repository for PVC snapshots"
  kritika-cache   = "kritika gateway download cache"
  pelican-backups = "pelican panel backups"
  site-backup     = "site backups"
  terraform-state = "Terraform remote state (authentik, minio, proxmox)"
}
