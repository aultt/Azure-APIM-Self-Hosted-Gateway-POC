# API Management Self-Hosted Gateway PoC

Terraform/OpenTofu example that puts an on-premises MCP server behind an Azure
API Management **self-hosted gateway**. The gateway runs in your Kubernetes
cluster. Clients in Azure call it through a site-to-site VPN, with an API key and
a rate limit.

⚠️ This exact stack has only been tested offline. The pattern ran in a home lab in
2026, with some parts created by hand. See
[what has been tested](DEPLOYMENT.md#what-has-been-tested).

This is a proof of concept, not a production baseline or compliance
certification. All names, IDs and addresses here are examples.

## Architecture

![Self-hosted gateway architecture](architecture.png)

Requests never pass through API Management in Azure. It holds the API
definitions, policies and keys, and the gateway fetches them.

The image is rendered from [architecture.mmd](architecture.mmd):

```sh
npx --yes --package @mermaid-js/mermaid-cli mmdc -i architecture.mmd -o architecture.png -b white -s 2
```

## Layout

| Path | Purpose |
|------|---------|
| `main.tf` | Names, resource group, API Management, gateway registration |
| `network.tf` | VNet, subnets, API Management subnet rules, private DNS |
| `vpn.tf` | VPN gateway and site-to-site connection |
| `identity.tf` | Entra application and the two custom roles the gateway needs |
| `api.tf`, [policies](policies/mcp.xml.tftpl) | API, product, client key, gateway policy |
| `client-vm.tf` | Optional test VM in Azure |
| [gateway](gateway/README.md) | Helm values and network policies for the cluster |
| [examples](examples/README.md) | Variable files for common setups |
| [tests](tests/poc.tftest.hcl) | Offline tests with mocked providers |
| [DEPLOYMENT.md](DEPLOYMENT.md) | Prerequisites, deploy, verify, troubleshooting |

## Validate offline

No Azure credentials needed:

```sh
tofu init -backend=false
tofu fmt -check -recursive
tofu validate
tofu test
```

## Deploy

⚠️ API Management and the VPN gateway bill by the hour, even when idle. Each can
take 45 minutes or more to create.

You also need a VPN device, a Kubernetes cluster and an MCP server on-premises.
Follow [DEPLOYMENT.md](DEPLOYMENT.md): the Azure part is only the first step.

`terraform` works in place of `tofu`. State is local by default and holds the VPN
key, the gateway's client secret and the API key: configure a protected backend for
anything shared, and never commit it.

## Design choices

- **Developer SKU.** Only the Developer and Premium tiers support self-hosted
  gateways. Developer has no SLA.
- **Internal mode.** API Management has no public endpoint, so the gateway's
  configuration sync also goes through the tunnel.
- **Entra ID sign-in for the gateway.** A gateway token lasts at most 30 days.
- **Host alias instead of on-premises DNS.** The Helm values tell the gateway pod
  where the private configuration endpoint is.
- **One DNS zone per hostname.** A zone for all of `azure-api.net` would break name
  resolution for every other API Management service used from the VNet.
- **The managed gateway answers 404.** The MCP server is reachable only from inside
  the cluster, so calls to API Management in Azure could not work.

## Security notes

- Clients call the gateway over **plain HTTP on port 8080**. The VPN encrypts the
  Azure side, but the API key is readable between your VPN device and the cluster.
  For anything beyond a PoC, add a certificate and use port 8081.
- The gateway needs an inbound firewall opening from the VNet. If that is not
  acceptable, look at Azure Relay hybrid connections, which only need outbound access.
- Give the MCP server a read-only Proxmox token. The gateway checks who calls, not
  what a tool does.

## Not covered

The MCP server itself, on-premises VPN and firewall configuration, a gateway
certificate, per-user authorization, and monitoring.

## License

[MIT](LICENSE)
