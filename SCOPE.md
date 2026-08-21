# SCOPE — terraform-azurerm-bastion-host

## Design intent
Secure by default in what it defaults, but NOT callable empty: the module sets `sku = "Standard"` (the
provider's own default is `Basic`) with every convenience and exposure feature off, and both Basic and
Standard require an `ip_configuration` carrying a `public_ip_address_id`. A call supplying neither fails
at plan, in the provider's diff customiser. Each relaxation is an explicit caller opt-in.

## In scope
- `azurerm_bastion_host` — a single resource named `this`, with its optional `ip_configuration` block rendered dynamically.

## Consumes
| Input | Type | Source module |
|---|---|---|
| `resource_group_name` | `string` | `terraform-azurerm-resource-group` (`name`) |
| `location` | `string` | caller / `terraform-azurerm-resource-group` (`location`) |
| `ip_configuration.subnet_id` | `string` | `terraform-azurerm-virtual-network` (`subnet_ids["AzureBastionSubnet"]`) |
| `ip_configuration.public_ip_address_id` | `string` | `terraform-azurerm-public-ip` (`id`) |
| `virtual_network_id` (Developer SKU only) | `string` | `terraform-azurerm-virtual-network` (`id`) |

## Out of scope / consumed by id
- The resource group — owned by `terraform-azurerm-resource-group`; consumed by name.
- The Virtual Network and the `AzureBastionSubnet` subnet — owned by `terraform-azurerm-virtual-network`; consumed by `id`. This module never creates or renames the subnet.
- The public IP — owned by `terraform-azurerm-public-ip`; consumed by `id`.
- Diagnostic settings and role assignments — owned by their own modules; they consume this module's `id`.

## 🔑 Required Azure RBAC Roles / Permissions
- `Network Contributor` on the target resource group (create/update/delete the Bastion Host), **or** a custom role holding `Microsoft.Network/bastionHosts/*` scoped to the resource group.
- Read on the referenced subnet and public IP (`Microsoft.Network/virtualNetworks/subnets/read`, `Microsoft.Network/publicIPAddresses/read`) so the association can resolve — covered by `Network Contributor` at a shared scope, or granted explicitly for least privilege.

## Azure Prerequisites
- The `Microsoft.Network` resource provider registered on the target subscription.
- An existing resource group in a supported US Azure region.
- For Basic/Standard/Premium: an existing subnet named exactly `AzureBastionSubnet`, sized `/26` or larger, and an existing Standard-SKU, static public IP — both referenced by `id`.
- For the Developer SKU: an existing Virtual Network referenced by `id` (no subnet or public IP).
- The caller configures the `provider "azurerm" { features {} }` block, auth, subscription, and region; the module declares none of these.

## Emits
| Output | Description | Kind |
|---|---|---|
| `id` | The Azure Resource ID of the Bastion Host (/subscriptions/.../resourceGroups/<rg>/providers/Microsoft.Network/bastionHosts/<name>) | Passthrough |
| `name` | The name of the Bastion Host | Passthrough |
| `resource_group_name` | The resource group holding the Bastion Host | Passthrough |
| `location` | The Azure region of the Bastion Host, in the provider's normalized form (for example "eastus" even when "East US" was supplied) | Passthrough |
| `dns_name` | The platform-assigned fully qualified domain name of the Bastion Host | Passthrough |
| `sku` | The Bastion Host SKU in force: Developer, Basic, Standard or Premium | Passthrough |
| `scale_units` | The number of host instances backing the Bastion, between 2 and 50 | Passthrough |
| `scale_units_are_fixed_at_two` | Derived | Passthrough |
| `zones` | The Availability Zones the Bastion Host is pinned to, or an empty set when placement is left to the platform | Passthrough |
| `hourly_charge_applies` | Derived, and consequential because nothing in the plan says it | Passthrough |
| `subnet_id` | The Resource ID of the AzureBastionSubnet hosting the Bastion, or null on a Developer-SKU host, which binds to a virtual network instead | Derived |
| `public_ip_address_id` | The Resource ID of the public IP associated with the Bastion Host, or null when none is attached | Derived |
| `virtual_network_id` | The Resource ID of the virtual network a Developer-SKU Bastion is bound to, or null on every other SKU | Derived |
| `subnet_prefix_size_checked_by_azure_only` | Constant true, and it earns its place because the gap is invisible | Constant |
| `private_only_enabled` | Whether Azure deployed this Bastion in private-only mode, meaning it carries no public IP and is reachable only from within the connected network | Passthrough |
| `private_only_deployment_expected` | Derived from the configuration, and reported because the choice is SILENT | Derived |
| `reachable_without_portal_signin` | Derived, stated positively so a security review does not have to reason through a double negative | Passthrough |
| `reachable_by_private_ip` | Derived, stated positively | Passthrough |
| `clipboard_transfer_permitted` | Derived, stated positively | Passthrough |
| `data_movement_paths_enabled` | Derived | Passthrough |
| `sessions_are_recorded` | Derived, stated positively | Passthrough |
| `kerberos_enabled` | Whether Kerberos authentication is available for domain-joined targets | Passthrough |
| `sku_feature_gates_enforced_at_apply_not_plan` | Constant true, and the most consequential fact this module reports | Constant |
| `replacement_removes_only_management_path` | Constant true | Constant |
| `plan_requires_no_credential_read` | Constant true | Constant |
| `tags` | The tags applied to the Bastion Host | Passthrough |

> No plaintext secret is emitted; any unavoidable secret output would be marked `sensitive = true`.

## Provider gotchas
- `name`, `resource_group_name`, and `location` are immutable — changing any forces replacement.
- The entire `ip_configuration` block is immutable — `name`, `subnet_id`, and `public_ip_address_id` each force replacement when changed.
- `virtual_network_id` (Developer SKU) and `zones` are force-new — changing either replaces the Bastion Host.
- Downgrading `sku` forces replacement; upgrading (e.g. Basic → Standard → Premium) is an in-place update.
- The hosting subnet must be named exactly `AzureBastionSubnet` -- enforced by the PROVIDER, in a schema
  validator that rejects a wrong name at `terraform plan`, offline -- and be at least `/26`, which only Azure checks, at
  apply. This module consumes that subnet by `id` and never manages it.
- Feature flags are SKU-gated: `file_copy_enabled`, `ip_connect_enabled`, `kerberos_enabled`, `shareable_link_enabled`, and `tunneling_enabled` require `Standard` or `Premium`; `session_recording_enabled` requires `Premium`. `scale_units` is fixed at 2 on `Basic`.
- The Developer SKU uses `virtual_network_id` instead of `ip_configuration`. The provider requires
  `virtual_network_id` for Developer and rejects it on other SKUs, at create -- but it declares no mutual
  exclusion between the two, so setting both draws no Terraform complaint.
- The provider will not initialize without a caller-side `features {}` block; that belongs to the root module, not here.

## Design decisions
- Per this module suite's single-primary-resource convention, the resource is named `this`.
- Per this suite's secure-by-default convention the module defaults `sku` to `Standard` -- the provider's
  own default is `Basic` -- with every convenience and exposure feature (`file_copy_enabled`,
  `ip_connect_enabled`, `shareable_link_enabled`, `tunneling_enabled`, `kerberos_enabled`,
  `session_recording_enabled`) off until the caller opts in. Note this does NOT make the module callable
  with no arguments: Basic and Standard both require an `ip_configuration` carrying a
  `public_ip_address_id`, so a call omitting it fails in the provider's diff customiser at plan. Bastion
  is itself the secure-access mechanism, so target VMs need no public IP.
- These are this module suite's conventions; all argument facts are confirmed against the live provider schema.
