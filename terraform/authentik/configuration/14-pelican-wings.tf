data "bitwarden-secrets_secret" "pelican-wings0" {
  id = "36f92b01-d742-45da-b595-b3fd003a4136"
}

# authentik 2026.11 turned RAC endpoints into devices (same UUID) and dropped their settings.
# Devices can't be managed from Terraform yet: access_group is set by hand, and the policy
# binding targets the device's policy binding model UUID.
locals {
  pelican-wings-devices = {
    pelican-wings0 = { uuid = "adbdd7df-0271-4fae-91f8-69a74a95d884", pbm = "d3afecba-038b-4ee9-a420-0cf7b5387ebd" }
  }
}

resource "authentik_endpoints_device_access_group" "pelican-wings" {
  name = "Pelican Wings"
}

resource "authentik_property_mapping_provider_rac" "pelican-wings-ssh-username" {
  name = "Pelican Wings SSH Username Mapping"
  settings = jsonencode({
    "username" : "ubuntu"
  })

}

resource "authentik_property_mapping_provider_rac" "pelican-wings-ssh-key" {
  name       = "Pelican Wings SSH Key"
  expression = <<EOF
keys = ${jsonencode({ (local.pelican-wings-devices.pelican-wings0.uuid) = data.bitwarden-secrets_secret.pelican-wings0.value })}
key = keys.get(str(device.device_uuid))
return {"private-key": key} if key else {}
EOF
}

resource "authentik_provider_rac" "pelican-wings" {
  name                = "Pelican Wings RAC Provider"
  access_group        = authentik_endpoints_device_access_group.pelican-wings.id
  authorization_flow  = data.authentik_flow.default-provider-authorization-implicit-consent.id
  connection_expiry   = "hours=2"
  maximum_connections = -1
  property_mappings = [
    authentik_property_mapping_provider_rac.pelican-wings-ssh-key.id,
    authentik_property_mapping_provider_rac.pelican-wings-ssh-username.id,
  ]
}

resource "authentik_application" "pelican-wings" {
  name              = "Pelican Wings"
  slug              = "pelican-wings"
  protocol_provider = authentik_provider_rac.pelican-wings.id
  meta_icon         = "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/svg/docker-moby.svg"
}

resource "authentik_group" "pelican-wings-ssh" {
  name    = "Pelican Wings SSH Access"
  parents = [authentik_group.pelican-access.id]
}

resource "authentik_policy_binding" "pelican-wings-ssh" {
  target = authentik_application.pelican-wings.uuid
  group  = authentik_group.pelican-wings-ssh.id
  order  = 10
}

resource "authentik_policy_binding" "pelican-wings0-ssh" {
  target = local.pelican-wings-devices.pelican-wings0.pbm
  group  = authentik_group.pelican-wings-ssh.id
  order  = 10

  # The API takes the device's policy binding model UUID but reads back the device UUID
  lifecycle {
    ignore_changes = [target]
  }
}
