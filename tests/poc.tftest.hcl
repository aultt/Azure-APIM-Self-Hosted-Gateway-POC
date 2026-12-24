# Offline: every provider is mocked, so no credentials or Azure calls are needed.
mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id = "00000000-0000-4000-8000-000000000001"
      object_id = "00000000-0000-4000-8000-000000000002"
    }
  }
  mock_resource "azurerm_resource_group" {
    defaults = { id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example" }
  }
  mock_resource "azurerm_virtual_network" {
    defaults = { id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.Network/virtualNetworks/vnet" }
  }
  mock_resource "azurerm_subnet" {
    defaults = { id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.Network/virtualNetworks/vnet/subnets/GatewaySubnet" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.Network/networkSecurityGroups/nsg" }
  }
  mock_resource "azurerm_public_ip" {
    defaults = {
      id         = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.Network/publicIPAddresses/pip"
      ip_address = "203.0.113.20"
    }
  }
  mock_resource "azurerm_virtual_network_gateway" {
    defaults = { id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.Network/virtualNetworkGateways/vpngw" }
  }
  mock_resource "azurerm_local_network_gateway" {
    defaults = { id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.Network/localNetworkGateways/lgw" }
  }
  mock_resource "azurerm_network_interface" {
    defaults = {
      id                 = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.Network/networkInterfaces/nic"
      private_ip_address = "10.100.0.36"
    }
  }
  mock_resource "azurerm_api_management" {
    defaults = {
      id                   = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.ApiManagement/service/apim"
      private_ip_addresses = ["10.100.0.4"]
      identity = {
        principal_id = "00000000-0000-4000-8000-000000000004"
        tenant_id    = "00000000-0000-4000-8000-000000000001"
      }
    }
  }
  mock_resource "azurerm_api_management_gateway" {
    defaults = { id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.ApiManagement/service/apim/gateways/onprem" }
  }
  mock_resource "azurerm_api_management_api" {
    defaults = { id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.ApiManagement/service/apim/apis/mcp" }
  }
  mock_resource "azurerm_api_management_product" {
    defaults = { id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.ApiManagement/service/apim/products/mcp" }
  }
  mock_resource "azurerm_role_definition" {
    defaults = { role_definition_resource_id = "/subscriptions/00000000-0000-4000-8000-000000000003/providers/Microsoft.Authorization/roleDefinitions/00000000-0000-4000-8000-000000000005" }
  }
}

mock_provider "azuread" {
  mock_resource "azuread_application" {
    defaults = {
      id        = "/applications/00000000-0000-4000-8000-000000000006"
      client_id = "00000000-0000-4000-8000-000000000007"
    }
  }
  mock_resource "azuread_service_principal" {
    defaults = {
      id        = "/servicePrincipals/00000000-0000-4000-8000-000000000008"
      object_id = "00000000-0000-4000-8000-000000000008"
    }
  }
  mock_resource "azuread_application_password" {
    defaults = { value = "mock-value" }
  }
}

mock_provider "random" {
  mock_resource "random_id" {
    defaults = { hex = "a1b2c3" }
  }
}

mock_provider "time" {
  mock_resource "time_rotating" {
    defaults = {
      id      = "2026-01-01T00:00:00Z"
      rfc3339 = "2026-01-01T00:00:00Z"
    }
  }
}

variables {
  publisher_email          = "apim@example.com"
  onprem_public_ip         = "203.0.113.10"
  onprem_address_space     = ["192.168.10.0/24"]
  gateway_load_balancer_ip = "192.168.10.240"
  vpn_shared_key           = "example-only-example-only-example-only"
}

run "defaults" {
  command = apply

  assert {
    condition     = azurerm_api_management.this.virtual_network_type == "Internal"
    error_message = "API Management must have no public endpoint."
  }
  assert {
    condition     = local.subnets == ["10.100.0.0/27", "10.100.0.32/27", "10.100.0.64/27"]
    error_message = "Subnets must be separate /27 blocks."
  }
  assert {
    condition     = length(azurerm_linux_virtual_machine.client) == 0 && output.client_vm_private_ip == null
    error_message = "The test VM must be opt-in."
  }
  assert {
    condition     = output.mcp_url == "http://192.168.10.240:8080/proxmox/mcp"
    error_message = "Clients must be given the on-premises gateway address."
  }
  assert {
    condition     = !contains([for z in azurerm_private_dns_zone.apim : z.name], "azure-api.net") && length(azurerm_private_dns_zone.apim) == 6
    error_message = "DNS zones must cover only this service's hostnames."
  }
}

run "gateway_identity" {
  command = apply

  assert {
    condition     = contains(azurerm_role_definition.gateway_reader.permissions[0].data_actions, "Microsoft.ApiManagement/service/gateways/getConfiguration/action") && length(coalesce(azurerm_role_definition.gateway_reader.permissions[0].actions, [])) == 0
    error_message = "Reading gateway configuration is a data action."
  }
  assert {
    condition     = azurerm_role_assignment.gateway_reader.scope == azurerm_api_management.this.id && azurerm_role_assignment.gateway_reader.principal_id == azuread_service_principal.gateway.object_id
    error_message = "The gateway's application may read only this service's configuration."
  }
  assert {
    condition     = azurerm_role_assignment.access_validator.principal_id == azurerm_api_management.this.identity[0].principal_id
    error_message = "API Management must be able to check the gateway's access."
  }
  assert {
    condition     = azuread_application_password.gateway.end_date == "2026-06-30T00:00:00Z"
    error_message = "The secret must last 180 days, 30 more than its rotation."
  }
}

run "policy" {
  command = apply

  assert {
    condition     = strcontains(azurerm_api_management_api_policy.mcp.xml_content, "calls=\"120\"") && strcontains(azurerm_api_management_api_policy.mcp.xml_content, "base-url=\"http://proxmox-mcp.mcp.svc.cluster.local:8080\"")
    error_message = "The policy must limit calls and send them to the MCP server."
  }
  assert {
    condition     = strcontains(azurerm_api_management_api_policy.mcp.xml_content, "name=\"X-API-Key\" exists-action=\"delete\"")
    error_message = "The API key must not reach the MCP server."
  }
}

run "kubernetes_files" {
  command = apply

  assert {
    condition     = yamldecode(output.gateway_helm_values).gateway.deployment.dns.hostAliases[0].ip == "10.100.0.4" && yamldecode(output.gateway_helm_values).gateway.configuration.uri == "https://${yamldecode(output.gateway_helm_values).gateway.deployment.dns.hostAliases[0].hostnames[0]}"
    error_message = "The configuration endpoint must resolve to the private address."
  }
  assert {
    condition     = yamldecode(output.gateway_helm_values).service.loadBalancer.ip == "192.168.10.240" && !strcontains(output.gateway_helm_values, "mock-value")
    error_message = "The values must set the load-balancer address and hold no secret."
  }
  assert {
    condition     = [for f in yamldecode(split("---\n", output.gateway_network_policy)[2]).spec.ingress[0].from : f.ipBlock.cidr] == ["10.100.0.0/16", "192.168.10.0/24", "10.42.0.0/16"]
    error_message = "Only the VNet, on-premises networks and pods may call the gateway."
  }
}

run "test_vm" {
  command = plan
  # A public key made for this test; its private half was deleted.
  variables { client_vm_ssh_public_key = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQC5uESpA0tguJk/ZjpMhfzhTXnKDKHgro6ZvL+GG5UGfZG5hVCRzQdz0fEavLLFhhVkxoukM23h0PT3QLQK5Eg9xzt7jIrDLoVyF16/+ssbnK+7GlHhuh6QjxCRzIMuALUVSoOdzZ6+SXUaXSl6eJcBKw1UOqBuOB/wfdimXPOIQhVPgFqa/VkuyqPjOxN1i5GwzUMToEVxHeQNdoLP2+Utxl08Dsh8Eck09M1BUSQmRqe7eLoRPWYXhxp/hw6AU0Iby4ewIp5i+eGnmc5adW2IIGI8kJ7YXbugRGxq7DTrz1Uv/jBPif+fpQI8EHVfxEhJz5UiIwfHWLYVA5LcEbzz example" }

  assert {
    condition     = length(azurerm_linux_virtual_machine.client) == 1 && azurerm_linux_virtual_machine.client["client"].disable_password_authentication
    error_message = "A public key must create one VM without password login."
  }
}

run "rejects_sku_without_self_hosted_gateways" {
  command = plan
  variables { apim_sku = "StandardV2_1" }
  expect_failures = [var.apim_sku]
}

run "rejects_non_az_vpn_sku" {
  command = plan
  variables { vpn_gateway_sku = "VpnGw1" }
  expect_failures = [var.vpn_gateway_sku]
}

run "rejects_backend_with_path" {
  command = plan
  variables { mcp_backend_url = "http://proxmox-mcp.mcp:8080/mcp" }
  expect_failures = [var.mcp_backend_url]
}

run "rejects_short_shared_key" {
  command = plan
  variables { vpn_shared_key = "short" }
  expect_failures = [var.vpn_shared_key]
}
