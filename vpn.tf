# AZ gateway SKUs reject a public IP without zones.
resource "azurerm_public_ip" "vpn" {
  name                = "pip-vpn-${local.name}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
  tags                = var.tags

  lifecycle {
    # Azure can add its own tags, which would otherwise force a new address.
    ignore_changes = [ip_tags]
  }
}

resource "azurerm_virtual_network_gateway" "this" {
  name                = "vpngw-${local.name}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  type                = "Vpn"
  vpn_type            = "RouteBased"
  sku                 = var.vpn_gateway_sku
  tags                = var.tags

  ip_configuration {
    name                          = "primary"
    public_ip_address_id          = azurerm_public_ip.vpn.id
    private_ip_address_allocation = "Dynamic"
    subnet_id                     = azurerm_subnet.gateway.id
  }
}

resource "azurerm_local_network_gateway" "onprem" {
  name                = "lgw-${local.name}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  gateway_address     = var.onprem_public_ip
  address_space       = var.onprem_address_space
  tags                = var.tags
}

resource "azurerm_virtual_network_gateway_connection" "onprem" {
  name                       = "cn-onprem-${local.name}"
  location                   = azurerm_resource_group.this.location
  resource_group_name        = azurerm_resource_group.this.name
  type                       = "IPsec"
  connection_protocol        = "IKEv2"
  virtual_network_gateway_id = azurerm_virtual_network_gateway.this.id
  local_network_gateway_id   = azurerm_local_network_gateway.onprem.id
  shared_key                 = var.vpn_shared_key
  tags                       = var.tags

  # The on-premises device must use the same values. Give it an ESP lifetime
  # below 25,650 s (95% of sa_lifetime) so it rekeys first: when Azure expired
  # the SA itself, the tunnel dropped for about 10 seconds.
  ipsec_policy {
    ike_encryption   = "AES256"
    ike_integrity    = "SHA256"
    dh_group         = "DHGroup14"
    ipsec_encryption = "AES256"
    ipsec_integrity  = "SHA256"
    pfs_group        = "PFS2048"
    sa_lifetime      = 27000
  }
}
