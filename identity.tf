# The gateway signs in to API Management's configuration endpoint as an Entra
# application. The alternative, a gateway token, expires after at most 30 days.

data "azurerm_client_config" "current" {}

resource "azuread_application" "gateway" {
  display_name = "app-gateway-${local.name}"
  owners       = [data.azurerm_client_config.current.object_id]
}

resource "azuread_service_principal" "gateway" {
  client_id = azuread_application.gateway.client_id
  owners    = [data.azurerm_client_config.current.object_id]
}

# An apply more than 150 days after the last one replaces the 180-day secret.
resource "time_rotating" "gateway_secret" {
  rotation_days = 150
}

resource "azuread_application_password" "gateway" {
  application_id = azuread_application.gateway.id
  display_name   = "self-hosted-gateway"
  end_date       = timeadd(time_rotating.gateway_secret.rfc3339, "4320h")

  rotate_when_changed = {
    rotation = time_rotating.gateway_secret.id
  }

  lifecycle {
    create_before_destroy = true
  }
}

# ── Two custom roles, both needed ────────────────────────────────────────────

# 1. The gateway may read its configuration. The permission is a data action:
#    a role that lists it under `actions` grants nothing.
resource "azurerm_role_definition" "gateway_reader" {
  name        = "APIM Gateway Configuration Reader ${random_id.suffix.hex}"
  scope       = azurerm_resource_group.this.id
  description = "Read the configuration of API Management self-hosted gateways."

  permissions {
    data_actions = ["Microsoft.ApiManagement/service/gateways/getConfiguration/action"]
  }

  assignable_scopes = [azurerm_resource_group.this.id]
}

resource "azurerm_role_assignment" "gateway_reader" {
  scope              = azurerm_api_management.this.id
  role_definition_id = azurerm_role_definition.gateway_reader.role_definition_resource_id
  principal_id       = azuread_service_principal.gateway.object_id
  principal_type     = "ServicePrincipal"
}

# 2. API Management itself may read role assignments, to check the first one.
resource "azurerm_role_definition" "access_validator" {
  name        = "APIM Configuration Access Validator ${random_id.suffix.hex}"
  scope       = azurerm_resource_group.this.id
  description = "Let API Management check who may read gateway configuration."

  permissions {
    actions = [
      "Microsoft.Authorization/denyAssignments/read",
      "Microsoft.Authorization/roleAssignments/read",
      "Microsoft.Authorization/roleDefinitions/read",
    ]
  }

  assignable_scopes = [azurerm_resource_group.this.id]
}

resource "azurerm_role_assignment" "access_validator" {
  scope              = azurerm_resource_group.this.id
  role_definition_id = azurerm_role_definition.access_validator.role_definition_resource_id
  principal_id       = azurerm_api_management.this.identity[0].principal_id
  principal_type     = "ServicePrincipal"
}
