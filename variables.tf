# ── Required ─────────────────────────────────────────────────────────────────

variable "publisher_email" {
  description = "Contact address API Management shows for the publisher. Azure sends service notices to it."
  type        = string
}

variable "onprem_public_ip" {
  description = "Public IPv4 address of the on-premises VPN device."
  type        = string

  validation {
    condition     = can(cidrhost("${var.onprem_public_ip}/32", 0))
    error_message = "onprem_public_ip must be a single IPv4 address."
  }
}

variable "onprem_address_space" {
  description = "On-premises networks reachable through the tunnel, as CIDR blocks. Must include the network the gateway's load-balancer address is in, and must not overlap vnet_address_space."
  type        = list(string)

  validation {
    condition     = length(var.onprem_address_space) > 0 && alltrue([for c in var.onprem_address_space : can(cidrhost(c, 0))])
    error_message = "onprem_address_space needs at least one valid CIDR block."
  }
}

variable "gateway_load_balancer_ip" {
  description = "On-premises address the Kubernetes load balancer (for example MetalLB) gives the self-hosted gateway. Clients in Azure call it on port 8080."
  type        = string

  validation {
    condition     = can(cidrhost("${var.gateway_load_balancer_ip}/32", 0))
    error_message = "gateway_load_balancer_ip must be a single IPv4 address."
  }
}

variable "vpn_shared_key" {
  description = "Pre-shared key for the site-to-site tunnel. Set it with TF_VAR_vpn_shared_key, not in a file. It is stored in state."
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.vpn_shared_key) >= 32
    error_message = "Use a random pre-shared key of at least 32 characters."
  }
}

# ── Optional ─────────────────────────────────────────────────────────────────

variable "subscription_id" {
  description = "Azure subscription. Null uses ARM_SUBSCRIPTION_ID."
  type        = string
  default     = null
}

variable "location" {
  description = "Azure region. It must have availability zones, which the VPN gateway needs."
  type        = string
  default     = "centralus"
}

variable "name_prefix" {
  description = "Prefix for resource names."
  type        = string
  default     = "apimshgw"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,11}$", var.name_prefix))
    error_message = "name_prefix must be 3-12 lowercase letters and digits, starting with a letter."
  }
}

variable "vnet_address_space" {
  description = "Address block for the VNet, /16 to /22. Subnets are cut from it."
  type        = string
  default     = "10.100.0.0/16"

  validation {
    condition     = can(cidrhost(var.vnet_address_space, 0)) && try(tonumber(split("/", var.vnet_address_space)[1]) >= 16 && tonumber(split("/", var.vnet_address_space)[1]) <= 22, false)
    error_message = "vnet_address_space must be a CIDR block between /16 and /22."
  }
}

variable "publisher_name" {
  description = "Publisher name API Management shows."
  type        = string
  default     = "Example"
}

variable "apim_sku" {
  description = "API Management SKU. Self-hosted gateways need Developer or Premium; Developer has no SLA."
  type        = string
  default     = "Developer_1"

  validation {
    condition     = can(regex("^(Developer_1|Premium_[1-9][0-9]*)$", var.apim_sku))
    error_message = "Self-hosted gateways need Developer_1 or Premium_<units>."
  }
}

variable "vpn_gateway_sku" {
  description = "VPN gateway SKU. Azure no longer accepts new gateways without the AZ suffix."
  type        = string
  default     = "VpnGw1AZ"

  validation {
    condition     = can(regex("^VpnGw[1-5]AZ$", var.vpn_gateway_sku))
    error_message = "vpn_gateway_sku must be VpnGw1AZ to VpnGw5AZ."
  }
}

variable "api_path" {
  description = "Path the API is published under: clients POST to /<api_path>/mcp."
  type        = string
  default     = "proxmox"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.api_path))
    error_message = "api_path must be lowercase letters, digits and hyphens."
  }
}

variable "mcp_backend_url" {
  description = "Base URL of the MCP server as the gateway pod sees it, without /mcp and without a trailing slash."
  type        = string
  default     = "http://proxmox-mcp.mcp.svc.cluster.local:8080"

  validation {
    condition     = can(regex("^https?://[A-Za-z0-9.:-]+$", var.mcp_backend_url))
    error_message = "mcp_backend_url must look like http://name.namespace.svc.cluster.local:8080, with no path."
  }
}

variable "rate_limit_calls_per_minute" {
  description = "Calls allowed per minute for each subscription key."
  type        = number
  default     = 120

  validation {
    condition     = var.rate_limit_calls_per_minute >= 1 && floor(var.rate_limit_calls_per_minute) == var.rate_limit_calls_per_minute
    error_message = "rate_limit_calls_per_minute must be a whole number of at least 1."
  }
}

variable "cluster_pod_cidr" {
  description = "Pod network of the Kubernetes cluster, allowed by the generated network policy because some CNIs rewrite load-balancer traffic to a pod-network address. The default is k3s's."
  type        = string
  default     = "10.42.0.0/16"
}

variable "client_vm_ssh_public_key" {
  description = "SSH public key for the test VM that calls the gateway from Azure. Null creates no VM."
  type        = string
  default     = null
}

variable "client_vm_size" {
  description = "Size of the test VM."
  type        = string
  default     = "Standard_B2s"
}

variable "tags" {
  description = "Tags for all resources that support them."
  type        = map(string)
  default     = {}
}
