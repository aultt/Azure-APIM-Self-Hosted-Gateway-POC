# Examples

Copy one to `terraform.tfvars` in the root folder and change the values.

| File | Sets up |
|------|---------|
| `test-vm.tfvars.example` | The PoC plus a VM in Azure to test from. It has no public address: SSH to `azureuser@<client_vm_private_ip>` through the tunnel. |
| `other-mcp-server.tfvars.example` | A different MCP server, path and rate limit |

Each also needs the `TF_VAR_vpn_shared_key` environment variable.
