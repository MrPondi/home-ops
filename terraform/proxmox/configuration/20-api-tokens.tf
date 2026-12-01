# API tokens for in-cluster consumers. Each token is written to Bitwarden as
# `proxmox-token-<name>` (JSON: PROXMOX_TOKEN_ID, PROXMOX_TOKEN_SECRET) for
# external-secrets to pick up. Tokens never expire, unlike the 2h password
# tickets a long-running client has to keep renewing.
locals {
  api_tokens = {
    homepage = "Homepage dashboard widgets"
    mcp      = "ToolHive Proxmox MCP server"
  }
}

resource "proxmox_virtual_environment_user" "svc-homelab" {
  user_id = "svc-homelab@pve"
  comment = "In-cluster API token owner - Managed by Terraform"
  enabled = true
}

# Read-only. Tokens share the user's privileges (privileges_separation = false),
# so this is the only ACL to manage.
resource "proxmox_acl" "svc-homelab" {
  user_id   = proxmox_virtual_environment_user.svc-homelab.user_id
  path      = "/"
  role_id   = "PVEAuditor"
  propagate = true
}

resource "proxmox_user_token" "this" {
  for_each = local.api_tokens

  user_id               = proxmox_virtual_environment_user.svc-homelab.user_id
  token_name            = each.key
  comment               = "${each.value} - Managed by Terraform"
  privileges_separation = false
}

resource "bitwarden-secrets_secret" "proxmox-token" {
  for_each = proxmox_user_token.this

  key        = "proxmox-token-${each.key}"
  project_id = data.bitwarden-secrets_secret.proxmox.project_id
  note       = "Proxmox API token ${each.value.id} - Managed by Terraform"
  value = jsonencode({
    PROXMOX_TOKEN_ID = each.value.id
    # `value` may be the full `<id>=<secret>` string; keep only the secret.
    PROXMOX_TOKEN_SECRET = regex("[^=]+$", each.value.value)
  })
}
