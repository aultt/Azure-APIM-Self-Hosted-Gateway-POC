# Gateway files

OpenTofu fills in these templates. Do not apply them directly.

| Template | Output | Use |
|----------|--------|-----|
| `values.yaml.tftpl` | `gateway_helm_values` | Values for Microsoft's `azure-api-management-gateway` chart |
| `networkpolicy.yaml.tftpl` | `gateway_network_policy` | Deny inbound traffic except from clients and other replicas |

Neither contains a secret. The client secret goes from the `gateway_secret_env` output
straight into the Kubernetes Secret `apim-gateway-entra`. The commands are in
[DEPLOYMENT.md](../DEPLOYMENT.md#3-gateway).

Files named `*.generated.yaml` are ignored by Git because they contain your tenant
and application IDs.
