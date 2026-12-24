# HTTP is allowed because clients call the gateway on port 8080, inside the
# tunnel. See "Security notes" in the README.
resource "azurerm_api_management_api" "mcp" {
  name                  = "mcp"
  resource_group_name   = azurerm_resource_group.this.name
  api_management_name   = azurerm_api_management.this.name
  revision              = "1"
  display_name          = "MCP server"
  path                  = var.api_path
  protocols             = ["http", "https"]
  api_type              = "http"
  subscription_required = true

  subscription_key_parameter_names {
    header = "X-API-Key"
    query  = "subscription-key"
  }
}

# Streamable HTTP uses one path: POST for JSON-RPC, GET for a server event
# stream, DELETE to end a session.
resource "azurerm_api_management_api_operation" "mcp" {
  for_each            = toset(["POST", "GET", "DELETE"])
  operation_id        = "mcp-${lower(each.key)}"
  api_name            = azurerm_api_management_api.mcp.name
  api_management_name = azurerm_api_management.this.name
  resource_group_name = azurerm_resource_group.this.name
  display_name        = "MCP ${each.key}"
  method              = each.key
  url_template        = "/mcp"
}

resource "azurerm_api_management_api_policy" "mcp" {
  api_name            = azurerm_api_management_api.mcp.name
  api_management_name = azurerm_api_management.this.name
  resource_group_name = azurerm_resource_group.this.name

  xml_content = templatefile("${path.module}/policies/mcp.xml.tftpl", {
    backend_url      = var.mcp_backend_url
    calls_per_minute = var.rate_limit_calls_per_minute
  })
}

# Publishes the API on the self-hosted gateway.
resource "azurerm_api_management_gateway_api" "mcp" {
  gateway_id = azurerm_api_management_gateway.onprem.id
  api_id     = azurerm_api_management_api.mcp.id

  lifecycle {
    # Azure returns the ID with ";rev=1" added, which would show as a change.
    ignore_changes       = [api_id]
    replace_triggered_by = [azurerm_api_management_api.mcp.id]
  }
}

resource "azurerm_api_management_product" "mcp" {
  product_id            = "mcp"
  api_management_name   = azurerm_api_management.this.name
  resource_group_name   = azurerm_resource_group.this.name
  display_name          = "MCP"
  description           = "On-premises MCP server through the self-hosted gateway"
  subscription_required = true
  approval_required     = true
  subscriptions_limit   = 1
  published             = true
}

resource "azurerm_api_management_product_api" "mcp" {
  api_name            = azurerm_api_management_api.mcp.name
  product_id          = azurerm_api_management_product.mcp.product_id
  api_management_name = azurerm_api_management.this.name
  resource_group_name = azurerm_resource_group.this.name
}

# One key per client, so each can be limited and revoked on its own.
resource "azurerm_api_management_subscription" "client" {
  api_management_name = azurerm_api_management.this.name
  resource_group_name = azurerm_resource_group.this.name
  product_id          = azurerm_api_management_product.mcp.id
  display_name        = "azure-client"
  state               = "active"
  allow_tracing       = false
}
