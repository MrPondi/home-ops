resource "authentik_provider_proxy" "metube" {
  name          = "MeTube Proxy Provider"
  external_host = "https://metube.pondi.dev"

  authorization_flow = data.authentik_flow.default-provider-authorization-implicit-consent.id
  invalidation_flow  = data.authentik_flow.default-invalidation-flow.id

  mode = "forward_single"

  access_token_validity = "hours=6"
}

resource "authentik_outpost_provider_attachment" "metube" {
  outpost           = data.authentik_outpost.embedded.id
  protocol_provider = authentik_provider_proxy.metube.id
}

resource "authentik_application" "metube" {
  name              = "MeTube"
  slug              = "metube"
  protocol_provider = authentik_provider_proxy.metube.id
  meta_icon         = "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/svg/metube.svg"
  meta_launch_url   = "https://metube.pondi.dev"
  open_in_new_tab   = true
}

resource "authentik_policy_binding" "metube-access" {
  target = authentik_application.metube.uuid
  group  = authentik_group.jellyfin-users.id
  order  = 10
}
