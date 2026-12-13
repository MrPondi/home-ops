# Read-only API identity for the ToolHive authentik MCP server
resource "authentik_user" "toolhive-mcp" {
  username = "toolhive-mcp"
  name     = "ToolHive MCP Service-Account"
  path     = "goauthentik.io"
  type     = "service_account"
  roles    = [authentik_rbac_role.read-only.id]
}

resource "authentik_rbac_role" "read-only" {
  name = "Read-only"
}

locals {
  # Every authentik view_ permission except those revealing key material or password hashes:
  # core.view_token_key, crypto.view_certificatekeypair_key, agent.view_enrollment_token_key,
  # agent.view_appleunlockkey, unique_password.view_userpasswordhistory. New models added by
  # authentik upgrades stay unreadable until listed here.
  read-only-permissions = [
    "authentik_agents.view_agent",
    "authentik_blueprints.view_blueprintinstance",
    "authentik_brands.view_brand",
    "authentik_brands.view_brandclientcertificate",
    "authentik_core.view_actor",
    "authentik_core.view_application",
    "authentik_core.view_applicationentitlement",
    "authentik_core.view_authenticatedsession",
    "authentik_core.view_group",
    "authentik_core.view_groupancestrynode",
    "authentik_core.view_groupparentagenode",
    "authentik_core.view_grouprole",
    "authentik_core.view_groupsourceconnection",
    "authentik_core.view_objectattribute",
    "authentik_core.view_propertymapping",
    "authentik_core.view_provider",
    "authentik_core.view_providerpropertymapping",
    "authentik_core.view_source",
    "authentik_core.view_sourcegrouppropertymapping",
    "authentik_core.view_sourceuserpropertymapping",
    "authentik_core.view_token",
    "authentik_core.view_user",
    "authentik_core.view_user_applications",
    "authentik_core.view_useractivity",
    "authentik_core.view_usergroup",
    "authentik_core.view_userrole",
    "authentik_core.view_usersourceconnection",
    "authentik_crypto.view_certificatekeypair",
    "authentik_crypto.view_certificatekeypair_certificate",
    "authentik_endpoints.view_connector",
    "authentik_endpoints.view_device",
    "authentik_endpoints.view_deviceaccessgroup",
    "authentik_endpoints.view_deviceconnection",
    "authentik_endpoints.view_devicefactsnapshot",
    "authentik_endpoints.view_deviceuserbinding",
    "authentik_endpoints.view_endpointstage",
    "authentik_endpoints_connectors_agent.view_agentconnector",
    "authentik_endpoints_connectors_agent.view_agentconnectorjwtfederationprovider",
    "authentik_endpoints_connectors_agent.view_agentdeviceconnection",
    "authentik_endpoints_connectors_agent.view_agentdeviceuserbinding",
    "authentik_endpoints_connectors_agent.view_appleauthorizationcode",
    "authentik_endpoints_connectors_agent.view_appleindependentsecureenclave",
    "authentik_endpoints_connectors_agent.view_applenonce",
    "authentik_endpoints_connectors_agent.view_deviceauthenticationtoken",
    "authentik_endpoints_connectors_agent.view_devicetoken",
    "authentik_endpoints_connectors_agent.view_enrollmenttoken",
    "authentik_endpoints_connectors_fleet.view_fleetconnector",
    "authentik_endpoints_connectors_google_chrome.view_googlechromeconnector",
    "authentik_endpoints_connectors_microsoft_intune.view_microsoftintuneconnector",
    "authentik_endpoints_connectors_microsoft_intune.view_microsoftintuneconnectorcertificateauthority",
    "authentik_enterprise.view_license",
    "authentik_enterprise.view_licenseusage",
    "authentik_events.view_event",
    "authentik_events.view_notification",
    "authentik_events.view_notificationrule",
    "authentik_events.view_notificationrulenotificationtransport",
    "authentik_events.view_notificationtransport",
    "authentik_events.view_notificationwebhookmapping",
    "authentik_flows.view_flow",
    "authentik_flows.view_flow_cache",
    "authentik_flows.view_flowstagebinding",
    "authentik_flows.view_flowtoken",
    "authentik_flows.view_stage",
    "authentik_lifecycle.view_lifecycleiteration",
    "authentik_lifecycle.view_lifecyclerule",
    "authentik_lifecycle.view_lifecyclerulenotificationtransport",
    "authentik_lifecycle.view_lifecyclerulereviewer",
    "authentik_lifecycle.view_lifecyclerulereviewergroup",
    "authentik_lifecycle.view_review",
    "authentik_lifecycle.view_userexpirationrule",
    "authentik_lifecycle.view_userexpirationrulenotificationtransport",
    "authentik_lifecycle.view_useroffboarding",
    "authentik_outposts.view_dockerserviceconnection",
    "authentik_outposts.view_kubernetesserviceconnection",
    "authentik_outposts.view_outpost",
    "authentik_outposts.view_outpostprovider",
    "authentik_outposts.view_outpostserviceconnection",
    "authentik_policies.view_policy",
    "authentik_policies.view_policy_cache",
    "authentik_policies.view_policybinding",
    "authentik_policies.view_policybindingmodel",
    "authentik_policies_dummy.view_dummypolicy",
    "authentik_policies_event_matcher.view_eventmatcherpolicy",
    "authentik_policies_expiry.view_passwordexpirypolicy",
    "authentik_policies_expression.view_expressionpolicy",
    "authentik_policies_geoip.view_geoippolicy",
    "authentik_policies_password.view_passwordpolicy",
    "authentik_policies_reputation.view_reputation",
    "authentik_policies_reputation.view_reputationpolicy",
    "authentik_policies_unique_password.view_uniquepasswordpolicy",
    "authentik_providers_google_workspace.view_googleworkspaceprovider",
    "authentik_providers_google_workspace.view_googleworkspaceprovidergroup",
    "authentik_providers_google_workspace.view_googleworkspaceprovidermapping",
    "authentik_providers_google_workspace.view_googleworkspaceproviderpropertymappingsgroup",
    "authentik_providers_google_workspace.view_googleworkspaceprovideruser",
    "authentik_providers_ldap.view_ldapprovider",
    "authentik_providers_microsoft_entra.view_microsoftentraprovider",
    "authentik_providers_microsoft_entra.view_microsoftentraprovidergroup",
    "authentik_providers_microsoft_entra.view_microsoftentraprovidermapping",
    "authentik_providers_microsoft_entra.view_microsoftentraproviderpropertymappingsgroup",
    "authentik_providers_microsoft_entra.view_microsoftentraprovideruser",
    "authentik_providers_oauth2.view_accesstoken",
    "authentik_providers_oauth2.view_authorizationcode",
    "authentik_providers_oauth2.view_devicetoken",
    "authentik_providers_oauth2.view_dynamicclientregistrationpropertymapping",
    "authentik_providers_oauth2.view_oauth2dynamicclientregistration",
    "authentik_providers_oauth2.view_oauth2provider",
    "authentik_providers_oauth2.view_oauth2providerjwtfederationprovider",
    "authentik_providers_oauth2.view_oauth2providerjwtfederationsource",
    "authentik_providers_oauth2.view_oauth2sessionlogin",
    "authentik_providers_oauth2.view_refreshtoken",
    "authentik_providers_oauth2.view_scopemapping",
    "authentik_providers_proxy.view_proxyprovider",
    "authentik_providers_proxy.view_proxysession",
    "authentik_providers_rac.view_connectiontoken",
    "authentik_providers_rac.view_racconnectionoverride",
    "authentik_providers_rac.view_racpropertymapping",
    "authentik_providers_rac.view_racprovider",
    "authentik_providers_radius.view_radiusprovider",
    "authentik_providers_radius.view_radiusproviderpropertymapping",
    "authentik_providers_saml.view_samlpropertymapping",
    "authentik_providers_saml.view_samlprovider",
    "authentik_providers_saml.view_samlproviderjwtfederationprovider",
    "authentik_providers_saml.view_samlsession",
    "authentik_providers_scim.view_scimmapping",
    "authentik_providers_scim.view_scimprovider",
    "authentik_providers_scim.view_scimprovidergroup",
    "authentik_providers_scim.view_scimprovidergroupfilter",
    "authentik_providers_scim.view_scimprovidergrouppropertymapping",
    "authentik_providers_scim.view_scimprovideruser",
    "authentik_providers_ssf.view_ssfprovider",
    "authentik_providers_ssf.view_ssfprovideroidcauthprovider",
    "authentik_providers_ssf.view_stream",
    "authentik_providers_ssf.view_streamevent",
    "authentik_providers_ws_federation.view_wsfederationprovider",
    "authentik_rbac.view_custompermission",
    "authentik_rbac.view_initialpermissions",
    "authentik_rbac.view_initialpermissionspermission",
    "authentik_rbac.view_media_files",
    "authentik_rbac.view_permissioncheck",
    "authentik_rbac.view_role",
    "authentik_rbac.view_system_info",
    "authentik_rbac.view_system_settings",
    "authentik_reports.view_dataexport",
    "authentik_requests.view_grantrequest",
    "authentik_requests.view_grantrequestapproval",
    "authentik_requests.view_grantrequesttarget",
    "authentik_requests.view_requestrule",
    "authentik_requests.view_requestrulebinding",
    "authentik_requests.view_requestrulechildbinding",
    "authentik_requests.view_requestrulenotificationtransport",
    "authentik_sources_kerberos.view_groupkerberossourceconnection",
    "authentik_sources_kerberos.view_kerberossource",
    "authentik_sources_kerberos.view_kerberossourcepropertymapping",
    "authentik_sources_kerberos.view_userkerberossourceconnection",
    "authentik_sources_ldap.view_groupldapsourceconnection",
    "authentik_sources_ldap.view_ldapsource",
    "authentik_sources_ldap.view_ldapsourcepropertymapping",
    "authentik_sources_ldap.view_userldapsourceconnection",
    "authentik_sources_oauth.view_groupoauthsourceconnection",
    "authentik_sources_oauth.view_oauthsource",
    "authentik_sources_oauth.view_oauthsourcepropertymapping",
    "authentik_sources_oauth.view_useroauthsourceconnection",
    "authentik_sources_plex.view_groupplexsourceconnection",
    "authentik_sources_plex.view_plexsource",
    "authentik_sources_plex.view_plexsourcepropertymapping",
    "authentik_sources_plex.view_userplexsourceconnection",
    "authentik_sources_saml.view_groupsamlsourceconnection",
    "authentik_sources_saml.view_samlsource",
    "authentik_sources_saml.view_samlsourcepropertymapping",
    "authentik_sources_saml.view_usersamlsourceconnection",
    "authentik_sources_scim.view_scimsource",
    "authentik_sources_scim.view_scimsourcegroup",
    "authentik_sources_scim.view_scimsourcepropertymapping",
    "authentik_sources_scim.view_scimsourceuser",
    "authentik_sources_telegram.view_grouptelegramsourceconnection",
    "authentik_sources_telegram.view_telegramsource",
    "authentik_sources_telegram.view_telegramsourcepropertymapping",
    "authentik_sources_telegram.view_usertelegramsourceconnection",
    "authentik_stages_account_lockdown.view_accountlockdownstage",
    "authentik_stages_authenticator_duo.view_authenticatorduostage",
    "authentik_stages_authenticator_duo.view_duodevice",
    "authentik_stages_authenticator_email.view_authenticatoremailstage",
    "authentik_stages_authenticator_email.view_emaildevice",
    "authentik_stages_authenticator_endpoint_gdtc.view_authenticatorendpointgdtcstage",
    "authentik_stages_authenticator_endpoint_gdtc.view_endpointdevice",
    "authentik_stages_authenticator_endpoint_gdtc.view_endpointdeviceconnection",
    "authentik_stages_authenticator_sms.view_authenticatorsmsstage",
    "authentik_stages_authenticator_sms.view_smsdevice",
    "authentik_stages_authenticator_static.view_authenticatorstaticstage",
    "authentik_stages_authenticator_static.view_staticdevice",
    "authentik_stages_authenticator_static.view_statictoken",
    "authentik_stages_authenticator_totp.view_authenticatortotpstage",
    "authentik_stages_authenticator_totp.view_totpdevice",
    "authentik_stages_authenticator_validate.view_authenticatorvalidatestage",
    "authentik_stages_authenticator_validate.view_authenticatorvalidatestageconfigurationstage",
    "authentik_stages_authenticator_validate.view_authenticatorvalidatestagewebauthnalloweddevicetype",
    "authentik_stages_authenticator_webauthn.view_authenticatorwebauthnstage",
    "authentik_stages_authenticator_webauthn.view_authenticatorwebauthnstagedevicetyperestriction",
    "authentik_stages_authenticator_webauthn.view_webauthndevice",
    "authentik_stages_authenticator_webauthn.view_webauthndevicetype",
    "authentik_stages_captcha.view_captchastage",
    "authentik_stages_consent.view_consentstage",
    "authentik_stages_consent.view_userconsent",
    "authentik_stages_deny.view_denystage",
    "authentik_stages_dummy.view_dummystage",
    "authentik_stages_email.view_emailstage",
    "authentik_stages_identification.view_identificationstage",
    "authentik_stages_identification.view_identificationstagesource",
    "authentik_stages_invitation.view_invitation",
    "authentik_stages_invitation.view_invitationstage",
    "authentik_stages_mtls.view_mutualtlsstage",
    "authentik_stages_mtls.view_mutualtlsstagecertificateauthority",
    "authentik_stages_password.view_passworddevice",
    "authentik_stages_password.view_passwordstage",
    "authentik_stages_prompt.view_prompt",
    "authentik_stages_prompt.view_promptstage",
    "authentik_stages_prompt.view_promptstagefield",
    "authentik_stages_prompt.view_promptstagevalidationpolicy",
    "authentik_stages_redirect.view_redirectstage",
    "authentik_stages_source.view_sourcestage",
    "authentik_stages_user_delete.view_userdeletestage",
    "authentik_stages_user_login.view_userloginstage",
    "authentik_stages_user_logout.view_userlogoutstage",
    "authentik_stages_user_write.view_userwritestage",
    "authentik_tasks.view_task",
    "authentik_tasks_schedules.view_schedule",
    "authentik_tenants.view_domain",
    "authentik_tenants.view_tenant",
  ]
}

resource "authentik_rbac_permission_role" "read-only" {
  for_each = toset(local.read-only-permissions)

  role       = authentik_rbac_role.read-only.id
  permission = each.value
}

resource "authentik_token" "toolhive-mcp" {
  identifier   = "toolhive-mcp"
  user         = authentik_user.toolhive-mcp.id
  description  = "ToolHive authentik MCP server (read-only) - Managed by Terraform"
  intent       = "api"
  expiring     = false
  retrieve_key = true
}

resource "bitwarden-secrets_secret" "toolhive-mcp" {
  key        = "authentik-mcp"
  project_id = data.bitwarden-secrets_secret.authentik.project_id
  note       = "authentik API token for the ToolHive MCP server (read-only role) - Managed by Terraform"
  value = jsonencode({
    AUTHENTIK_MCP_TOKEN = authentik_token.toolhive-mcp.key
  })
}

# Homepage authentik widget: user count + login/failed-login event volume only
resource "authentik_user" "homepage" {
  username = "homepage"
  name     = "Homepage Widget Service-Account"
  path     = "goauthentik.io"
  type     = "service_account"
  roles    = [authentik_rbac_role.homepage.id]
}

resource "authentik_rbac_role" "homepage" {
  name = "Homepage widget"
}

resource "authentik_rbac_permission_role" "homepage" {
  for_each = toset(["authentik_core.view_user", "authentik_events.view_event"])

  role       = authentik_rbac_role.homepage.id
  permission = each.value
}

resource "authentik_token" "homepage" {
  identifier   = "homepage"
  user         = authentik_user.homepage.id
  description  = "Homepage authentik widget - Managed by Terraform"
  intent       = "api"
  expiring     = false
  retrieve_key = true
}

resource "bitwarden-secrets_secret" "homepage" {
  key        = "authentik-homepage"
  project_id = data.bitwarden-secrets_secret.authentik.project_id
  note       = "authentik API token for the Homepage widget (user + event read) - Managed by Terraform"
  value = jsonencode({
    AUTHENTIK_HOMEPAGE_TOKEN = authentik_token.homepage.key
  })
}
