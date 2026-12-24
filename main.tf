resource "random_id" "suffix" {
  byte_length = 3
}

locals {
  # API Management names are globally unique.
  name = "${var.name_prefix}-${random_id.suffix.hex}"
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${local.name}"
  location = var.location
  tags     = var.tags
}

# Internal mode: every endpoint, including the one the self-hosted gateway reads
# its configuration from, answers only on a private address in the VNet.
resource "azurerm_api_management" "this" {
  name                = "apim-${local.name}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  publisher_name      = var.publisher_name
  publisher_email     = var.publisher_email
  sku_name            = var.apim_sku
  tags                = var.tags

  virtual_network_type = "Internal"
  virtual_network_configuration {
    subnet_id = azurerm_subnet.apim.id
  }

  identity {
    type = "SystemAssigned"
  }

  # The service cannot activate until its subnet has the required rules.
  depends_on = [azurerm_subnet_network_security_group_association.apim]
}

resource "azurerm_api_management_gateway" "onprem" {
  name              = "onprem"
  api_management_id = azurerm_api_management.this.id
  description       = "Self-hosted gateway in the on-premises Kubernetes cluster"

  location_data {
    name = "on-premises"
  }
}
