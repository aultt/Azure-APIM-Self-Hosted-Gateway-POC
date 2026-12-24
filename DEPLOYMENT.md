# Deployment

## Prerequisites

**Azure**

- `Owner`, or `Contributor` plus `User Access Administrator`, on the subscription.
  The stack creates two custom roles.
- Permission to register Entra applications.
- Resource providers `Microsoft.ApiManagement`, `Microsoft.Network` and, for the
  test VM, `Microsoft.Compute`. Register each with
  `az provider register --namespace <name>`.

**On-premises**

- A VPN device with a fixed public IPv4 address that supports IKEv2.
- A Kubernetes cluster that can give a Service a LAN address, for example with
  MetalLB, and enforces network policies. `kubectl` and `helm` on your machine.
- An MCP server in the cluster that speaks streamable HTTP at `/mcp`. The example
  expects a Service `proxmox-mcp` in namespace `mcp` on port 8080. Any MCP server
  works: set `mcp_backend_url`.
- Networks that do not overlap `10.100.0.0/16`, or another `vnet_address_space`.

## 1. Azure

```sh
az login
export ARM_SUBSCRIPTION_ID="<your-subscription-id>"
export TF_VAR_vpn_shared_key="$(openssl rand -base64 36)"
cp terraform.tfvars.example terraform.tfvars   # change every value
tofu init
tofu plan
tofu apply
```

Keep the pre-shared key somewhere safe: the VPN device and later applies need the
same value.

## 2. VPN device and firewall

Create an IKEv2 tunnel to `tofu output -raw vpn_gateway_public_ip`:

| Setting | Value |
|---------|-------|
| IKE | AES-256, SHA-256, DH group 14, lifetime 28,800 s |
| ESP | AES-256, SHA-256, PFS group 14, lifetime below 25,650 s, for example 24,000 s |
| Remote network | `tofu output -raw vnet_address_space` |

Then allow:

| From | To | Port |
|------|----|------|
| VNet | gateway load-balancer address | TCP 8080 |
| Kubernetes nodes | `tofu output -raw apim_private_ip` | TCP 443 |

## 3. Gateway

```sh
tofu output -raw gateway_helm_values > gateway/values.generated.yaml
tofu output -raw gateway_network_policy > gateway/networkpolicy.generated.yaml

kubectl create namespace apim-gateway
tofu output -raw gateway_secret_env |
  kubectl -n apim-gateway create secret generic apim-gateway-entra --from-env-file=/dev/stdin
kubectl apply -f gateway/networkpolicy.generated.yaml

helm upgrade --install apim-gateway azure-api-management-gateway \
  --repo https://azure.github.io/api-management-self-hosted-gateway/helm-charts/ \
  --version 1.15.1 --namespace apim-gateway \
  --values gateway/values.generated.yaml
```

Helm prints `cannot overwrite table with non table` for `hostAliases`. It is
harmless: the alias is set.

Chart 1.15.1 is the version that has run. 1.17.2 renders with the same values but has
not been run. Prefer a current version for anything you keep: the chart version also
selects the gateway image.

If the MCP server's namespace has network policies, allow traffic from namespace
`apim-gateway`.

## 4. Verify

**The gateway synced.** `Ready` is not enough, because the gateway keeps serving its
last configuration when it cannot reach API Management:

```sh
kubectl -n apim-gateway logs deploy/apim-gateway-azure-api-management-gateway |
  grep -E 'ConfigInitialSyncCompleted|TenantStarted'
```

**A client in Azure gets an answer.** From a machine in the VNet, such as the test
VM ([example](examples/README.md)), with `URL` from `tofu output -raw mcp_url` and
`API_KEY` from `tofu output -raw client_api_key`:

```sh
curl -sS -i "$URL" -H "X-API-Key: $API_KEY" -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"curl","version":"1"}}}'
```

Expect `200` and the server's name. Without the key, expect `401`.

## Rotate the gateway's secret

The secret lasts 180 days. The first `tofu apply` more than 150 days after it was
made replaces it **and removes the old one**, so update the cluster right away:

```sh
tofu output -raw gateway_secret_env |
  kubectl -n apim-gateway create secret generic apim-gateway-entra \
    --from-env-file=/dev/stdin --dry-run=client -o yaml | kubectl apply -f -
kubectl -n apim-gateway rollout restart deploy
```

Nothing rotates it if you never apply. After it expires, the gateway goes on with
stale configuration.

## Troubleshooting

| Symptom | Cause |
|---------|-------|
| Gateway log shows 403 on configuration | A role assignment is missing. Deleting the resource group deletes both, and the gateway still reports `Ready`. New assignments can take minutes to work. |
| Gateway cannot connect to the configuration endpoint | Tunnel down, TCP 443 blocked, or API Management got a new private address: regenerate the Helm values. |
| 404 for every call | The call reached API Management in Azure instead of the gateway, or the gateway has not synced. |
| 401 | Missing or wrong `X-API-Key`. |
| 406 from the MCP server | It is not seeing the `Accept` header the policy sets. |
| 421 from the MCP server | It checks the `Host` header: allow the name in `mcp_backend_url`. |
| 429 | Over the rate limit. `Retry-After` says how long to wait. |
| Tunnel drops for seconds every few hours | The device's ESP lifetime is not below Azure's. See step 2. |

## Remove

```sh
helm -n apim-gateway uninstall apim-gateway
kubectl delete namespace apim-gateway
tofu destroy
```

## What has been tested

**Live, in a home lab, April to August 2026:** the gateway on k3s with MetalLB
(chart 1.15.1 from June), signing in with an Entra application, in front of a
Proxmox MCP server. API Management ran on the Developer SKU in internal mode, with a
site-to-site VPN and this IPsec policy. The Entra application, custom roles and role
assignments were created by hand. There is no saved result of a call from an Azure VM.

**Offline only:**

- this combined stack, including creating the identity and roles with Terraform;
- the host alias, two replicas and one DNS zone per hostname;
- the `GET` and `DELETE` operations, unbuffered responses, the forced `Accept`
  header and the 404 on the managed gateway.

The tests use mocked providers. They check the configuration, not Azure's behavior.
