output "vpn_gateway_public_ip" {
  description = "Azure peer address to configure on the on-premises VPN device."
  value       = azurerm_public_ip.vpn.ip_address
}

output "vnet_address_space" {
  description = "Azure network to route into the tunnel and allow through the on-premises firewall to the gateway on TCP 8080."
  value       = var.vnet_address_space
}

output "apim_name" {
  description = "API Management service name."
  value       = azurerm_api_management.this.name
}

output "apim_private_ip" {
  description = "Private address of all API Management endpoints."
  value       = azurerm_api_management.this.private_ip_addresses[0]
}

output "mcp_url" {
  description = "URL clients in Azure call."
  value       = "http://${var.gateway_load_balancer_ip}:8080/${var.api_path}/mcp"
}

output "client_vm_private_ip" {
  description = "Address of the test VM, or null without one."
  value       = try(azurerm_network_interface.client["client"].private_ip_address, null)
}

output "client_api_key" {
  description = "Subscription key for the first client. Send it as X-API-Key."
  value       = azurerm_api_management_subscription.client.primary_key
  sensitive   = true
}

output "gateway_helm_values" {
  description = "Values for Microsoft's azure-api-management-gateway Helm chart."
  value = templatefile("${path.module}/gateway/values.yaml.tftpl", {
    gateway_name      = azurerm_api_management_gateway.onprem.name
    tenant_id         = data.azurerm_client_config.current.tenant_id
    client_id         = azuread_application.gateway.client_id
    configuration_dns = local.apim_hostnames.configuration
    apim_private_ip   = azurerm_api_management.this.private_ip_addresses[0]
    load_balancer_ip  = var.gateway_load_balancer_ip
  })
}

output "gateway_network_policy" {
  description = "Kubernetes network policies for the gateway's namespace."
  value = templatefile("${path.module}/gateway/networkpolicy.yaml.tftpl", {
    allowed_cidrs = concat([var.vnet_address_space], var.onprem_address_space, [var.cluster_pod_cidr])
  })
}

output "gateway_secret_env" {
  description = "The gateway's client secret as a key=value line for `kubectl create secret --from-env-file`."
  value       = "azure-ad-app-secret=${azuread_application_password.gateway.value}"
  sensitive   = true
}
