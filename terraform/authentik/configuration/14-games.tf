data "bitwarden-secrets_secret" "game-vnc" {
  id = "7f83df0a-c4bb-4fbd-b453-b50f014e3100"
}

# authentik 2026.11 turned RAC endpoints into devices (same UUIDs) and dropped their settings.
# Devices can't be managed from Terraform yet: their access_group is set by hand to the group below.
locals {
  game-devices = {
    game0 = "edad24cc-ac53-41b7-a95b-149389ba9266"
    game1 = "2678b6b7-579e-4897-9c86-b4a99662be27"
  }
  game-vnc-credentials = {
    (local.game-devices.game0) = { username = "game0", password = jsondecode(data.bitwarden-secrets_secret.game-vnc.value)["GAME0_PASSWORD"] }
    (local.game-devices.game1) = { username = "game1", password = jsondecode(data.bitwarden-secrets_secret.game-vnc.value)["GAME1_PASSWORD"] }
  }
}

resource "authentik_endpoints_device_access_group" "games" {
  name = "Games"
}

# wayvnc offers RSA-AES (TigerVNC) + Apple DH; guacd can only do the latter (username/password).
resource "authentik_property_mapping_provider_rac" "games-vnc" {
  name       = "Games VNC Credentials"
  expression = <<EOF
credentials = ${jsonencode(local.game-vnc-credentials)}
return {"read-only": "true", **credentials.get(str(device.device_uuid), {})}
EOF
}

resource "authentik_provider_rac" "games" {
  name                = "Games RAC Provider"
  access_group        = authentik_endpoints_device_access_group.games.id
  authorization_flow  = data.authentik_flow.default-provider-authorization-implicit-consent.id
  connection_expiry   = "hours=6"
  maximum_connections = -1
  property_mappings = [
    authentik_property_mapping_provider_rac.games-vnc.id,
  ]
}

resource "authentik_application" "game-vnc" {
  name              = "Game VNC"
  slug              = "game-vnc"
  protocol_provider = authentik_provider_rac.games.id
  meta_icon         = "https://api.iconify.design/fluent-emoji-flat/video-game.svg?height=none"
}

resource "authentik_group" "games-vnc" {
  name = "Games VNC Access"
}

resource "authentik_policy_binding" "games-vnc" {
  target = authentik_application.game-vnc.uuid
  group  = authentik_group.games-vnc.id
  order  = 10
}
