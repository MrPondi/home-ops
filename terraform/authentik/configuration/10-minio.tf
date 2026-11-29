data "bitwarden-secrets_secret" "minio" {
  id = "bf6713b4-8ae0-4100-9208-b3dc00d6a8ae"
}

resource "authentik_property_mapping_provider_scope" "minio" {
  name       = "MinIO Policy"
  scope_name = "minio"
  expression = <<EOF
entitlement_names = {
  entitlement.name
  for entitlement in request.user.app_entitlements(provider.application)
}

if request.user.is_superuser or "Admins" in entitlement_names:
    return {"policy": "consoleAdmin"}

buckets = set(${jsonencode(keys(var.minio_buckets))})
policies = sorted(f"bucket-{name}" for name in entitlement_names & buckets)
return {"policy": policies or "readonly"}
EOF
}

resource "authentik_provider_oauth2" "minio" {
  name          = "MinIO OAuth2 Provider"
  client_id     = jsondecode(data.bitwarden-secrets_secret.minio.value)["MINIO_OIDC_CLIENT_ID"]
  client_secret = jsondecode(data.bitwarden-secrets_secret.minio.value)["MINIO_OIDC_CLIENT_SECRET"]

  authorization_flow = data.authentik_flow.default-provider-authorization-implicit-consent.id
  invalidation_flow  = data.authentik_flow.default-invalidation-flow.id

  allowed_redirect_uris = [
    {
      matching_mode     = "strict",
      redirect_uri_type = "authorization",
      url               = "https://minio.pondi.dev/oauth_callback",
    }
  ]

  grant_types = [
    "authorization_code",
    "hybrid",
    "implicit",
    "client_credentials",
    "password",
    "urn:ietf:params:oauth:grant-type:device_code",
    "refresh_token"
  ]

  property_mappings = [
    authentik_property_mapping_provider_scope.minio.id,
    data.authentik_property_mapping_provider_scope.scope-email.id,
    data.authentik_property_mapping_provider_scope.scope-openid.id,
    data.authentik_property_mapping_provider_scope.scope-profile.id,
  ]

  signing_key = data.authentik_certificate_key_pair.self-signed.id
}

resource "authentik_application" "minio" {
  name              = "MinIO"
  slug              = "minio"
  protocol_provider = authentik_provider_oauth2.minio.id
  meta_icon         = "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/svg/minio.svg"
  meta_launch_url   = "https://minio.pondi.dev"
  open_in_new_tab   = true
}

resource "authentik_group" "minio-users" {
  name = "MinIO Users"
}

resource "authentik_group" "minio-admins" {
  name    = "MinIO Admins"
  parents = [authentik_group.minio-users.id]
}

resource "authentik_application_entitlement" "minio-admins" {
  name        = "Admins"
  application = authentik_application.minio.uuid
}

resource "authentik_policy_binding" "minio-admins-access" {
  target = authentik_application_entitlement.minio-admins.id
  group  = authentik_group.minio-admins.id
  order  = 10
}

resource "authentik_policy_binding" "minio-access" {
  target = authentik_application.minio.uuid
  group  = authentik_group.minio-users.id
  order  = 10
}

# Bucket entitlements: no bindings here, users/groups are bound to them in the authentik UI.
# Holding any of them replaces the default "readonly" policy with just those buckets.
resource "authentik_application_entitlement" "minio-bucket" {
  for_each = var.minio_buckets

  name        = each.key
  application = authentik_application.minio.uuid
}
