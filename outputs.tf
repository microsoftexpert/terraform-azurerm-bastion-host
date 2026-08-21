# -----------------------------------------------------------------------------
# Identity
# -----------------------------------------------------------------------------

output "id" {
  description = "The Azure Resource ID of the Bastion Host (/subscriptions/.../resourceGroups/<rg>/providers/Microsoft.Network/bastionHosts/<name>). This is the primary cross-module reference: diagnostic settings, role assignments and management locks all target it."
  value       = azurerm_bastion_host.this.id
}

output "name" {
  description = "The name of the Bastion Host. Force-new: it is a component of the Resource ID, so changing it destroys and recreates the host."
  value       = azurerm_bastion_host.this.name
}

output "resource_group_name" {
  description = "The resource group holding the Bastion Host. Force-new. Azure additionally requires the AzureBastionSubnet to sit in this same resource group and virtual network, a constraint this module cannot verify from a subnet ID alone."
  value       = azurerm_bastion_host.this.resource_group_name
}

output "location" {
  description = "The Azure region of the Bastion Host, in the provider's normalized form (for example \"eastus\" even when \"East US\" was supplied). Force-new."
  value       = azurerm_bastion_host.this.location
}

output "dns_name" {
  description = "The platform-assigned fully qualified domain name of the Bastion Host. Computed by Azure and NOT stable across replacement: any force-new change issues a new FQDN, so anything that has recorded this value needs updating after a replacement."
  value       = azurerm_bastion_host.this.dns_name
}

# -----------------------------------------------------------------------------
# Tier and capacity
# -----------------------------------------------------------------------------

output "sku" {
  description = "The Bastion Host SKU in force: Developer, Basic, Standard or Premium. Upgrading is an in-place update; downgrading is force-new, because Azure does not support downgrading a Bastion at all and Terraform expresses that as a destroy and recreate."
  value       = azurerm_bastion_host.this.sku
}

output "scale_units" {
  description = "The number of host instances backing the Bastion, between 2 and 50. This sets concurrent-session capacity."
  value       = azurerm_bastion_host.this.scale_units
}

output "scale_units_are_fixed_at_two" {
  description = "Derived. True when the SKU cannot scale (Basic or Developer), where 2 is the only value the provider accepts and any attempt to raise capacity fails during apply rather than at plan. False on Standard and Premium, where scale_units is adjustable in place."
  value       = contains(["Basic", "Developer"], azurerm_bastion_host.this.sku)
}

output "zones" {
  description = "The Availability Zones the Bastion Host is pinned to, or an empty set when placement is left to the platform. Force-new. Regional zone availability is not visible to this module; an unsupported zone is an apply-time rejection from Azure."
  value       = azurerm_bastion_host.this.zones
}

output "hourly_charge_applies" {
  description = "Derived, and consequential because nothing in the plan says it. True for Basic, Standard and Premium: Azure bills a Bastion by the hour from the moment it is deployed, whether or not anyone opens a session, so an idle Bastion left behind after a test is a standing cost. False for Developer, which carries no hourly charge. Outbound data transfer is billed separately on the paid SKUs."
  value       = azurerm_bastion_host.this.sku != "Developer"
}

# -----------------------------------------------------------------------------
# Binding
# -----------------------------------------------------------------------------

output "subnet_id" {
  description = "The Resource ID of the AzureBastionSubnet hosting the Bastion, or null on a Developer-SKU host, which binds to a virtual network instead. Force-new."
  value       = try(azurerm_bastion_host.this.ip_configuration[0].subnet_id, null)
}

output "public_ip_address_id" {
  description = "The Resource ID of the public IP associated with the Bastion Host, or null when none is attached. Force-new. Null on a Premium host means private-only deployment; null on Basic or Standard is rejected by the provider at plan."
  value       = try(azurerm_bastion_host.this.ip_configuration[0].public_ip_address_id, null)
}

output "virtual_network_id" {
  description = "The Resource ID of the virtual network a Developer-SKU Bastion is bound to, or null on every other SKU. Force-new. The provider validates this field only on create, never on update."
  value       = try(azurerm_bastion_host.this.virtual_network_id, null) == "" ? null : azurerm_bastion_host.this.virtual_network_id
}

output "subnet_prefix_size_checked_by_azure_only" {
  description = "Constant true, and it earns its place because the gap is invisible. The provider DOES enforce the subnet's name at plan time - it parses the subnet ID and requires the name to be exactly AzureBastionSubnet - but it applies no check whatsoever to the subnet's PREFIX SIZE. Azure requires /26 or larger for any Bastion deployed on or after 2 November 2021. A /27 subnet therefore produces a clean plan and a failed apply. Neither this module nor the provider can read a subnet's prefix from its Resource ID; verify the subnet on the virtual-network side."
  value       = true
}

# -----------------------------------------------------------------------------
# Network exposure
# -----------------------------------------------------------------------------

output "private_only_enabled" {
  description = "Whether Azure deployed this Bastion in private-only mode, meaning it carries no public IP and is reachable only from within the connected network. Computed by the platform: it cannot be set, only observed. Azure turns it on when the SKU is Premium and no public_ip_address_id was supplied."
  value       = azurerm_bastion_host.this.private_only_enabled
}

output "private_only_deployment_expected" {
  description = "Derived from the configuration, and reported because the choice is SILENT. Premium with no public_ip_address_id selects private-only deployment; nothing in the plan announces that, and the difference between a Bastion reachable from the internet and one that is not is decided by the absence of a field rather than by any explicit toggle. Compare this against private_only_enabled after apply to confirm Azure agreed."
  value       = var.sku == "Premium" && try(var.ip_configuration.public_ip_address_id, null) == null
}

output "reachable_without_portal_signin" {
  description = "Derived, stated positively so a security review does not have to reason through a double negative. True when shareable links are enabled, which lets a recipient reach a target through this Bastion WITHOUT an Azure portal sign-in - so the access is not gated by the Entra sign-in and Conditional Access policy that governs every other path to it, and the link itself is the credential. False means every session begins with a portal sign-in."
  value       = azurerm_bastion_host.this.shareable_link_enabled
}

output "reachable_by_private_ip" {
  description = "Derived, stated positively. True when IP Connect is enabled, so sessions may target any reachable private address - a peered VNet, an on-premises host across a gateway - and not only VMs in this Bastion's own virtual network. The reachable set is then defined by routing rather than by the Azure resource graph, which is not something an RBAC review of the VMs will show."
  value       = azurerm_bastion_host.this.ip_connect_enabled
}

# -----------------------------------------------------------------------------
# Data movement and audit posture
# -----------------------------------------------------------------------------

output "clipboard_transfer_permitted" {
  description = "Derived, stated positively. True when copy/paste is available inside web-based sessions. The provider stores this field INVERTED on the wire, as disableCopyPaste, and only transmits it when the value is false; this output restates the posture in the direction a reviewer reads it. Note that disabling copy/paste is a Standard/Premium capability in the Azure feature matrix even though the provider applies no SKU gate to the field, so a false value may not take effect on Basic or Developer."
  value       = azurerm_bastion_host.this.copy_paste_enabled
}

output "data_movement_paths_enabled" {
  description = "Derived. The list of enabled paths by which data can leave a target VM through this Bastion, so that the egress surface is one value rather than several fields a reviewer must assemble. An empty list means sessions are view-and-type only. Note that native-client tunneling carries an arbitrary TCP stream, so the browser client's file and clipboard controls do not describe what a native client can move through it."
  value = compact([
    azurerm_bastion_host.this.copy_paste_enabled ? "clipboard" : "",
    azurerm_bastion_host.this.file_copy_enabled ? "file_copy" : "",
    azurerm_bastion_host.this.tunneling_enabled ? "native_client_tunnel" : "",
  ])
}

output "sessions_are_recorded" {
  description = "Derived, stated positively. True when session recording is on, so administrative access to the VMs behind this Bastion produces evidence. False means that access is unrecorded - which is usually the fact a regulated environment needs to know, and it is not an error condition Terraform will ever report. Recording requires the Premium SKU and begins with new sessions only."
  value       = azurerm_bastion_host.this.session_recording_enabled
}

output "kerberos_enabled" {
  description = "Whether Kerberos authentication is available for domain-joined targets. True here is necessary but not sufficient: Kerberos also needs the target VNet's DNS to resolve the domain controllers, which Terraform cannot see, so a true value can apply cleanly and still fail at connection time."
  value       = azurerm_bastion_host.this.kerberos_enabled
}

# -----------------------------------------------------------------------------
# Reported provider behaviour
# -----------------------------------------------------------------------------

output "sku_feature_gates_enforced_at_apply_not_plan" {
  description = "Constant true, and the most consequential fact this module reports. The provider checks every SKU/feature pairing - file copy, IP connect, Kerberos, shareable links, tunneling, session recording, scale units above 2 - inside its create and update functions, NOT in a plan-time diff customization. A mismatched call therefore produces a clean, approved plan and then fails partway through apply. Only the Basic/Standard public-IP requirement is checked during plan. This module places the missing checks on its own `sku` variable so they fire at plan; that is a module-level safeguard, not a provider one, and it disappears if the resource is called directly."
  value       = true
}

output "replacement_removes_only_management_path" {
  description = "Constant true. Every force-new field on this resource - name, resource_group_name, location, zones, virtual_network_id, and each field of ip_configuration - destroys and recreates the Bastion Host. Because the Bastion exists so that its target VMs need no public IP, that replacement window is a window with no management path to those VMs at all, and the new host answers on a different dns_name. The plan shows a replacement; it does not show that the replacement is an outage of your access route."
  value       = true
}

output "plan_requires_no_credential_read" {
  description = "Constant true. Refreshing this resource performs a single ARM GET and reads no keys, secrets or connection strings, so a principal holding only read permission on the Bastion Host can refresh and plan it. Plan access is not credential access here, and this module emits no secret of any kind. Where a module must emit a secret this suite marks it sensitive - which redacts it from plan output and does NOT encrypt state; the value would still sit in plaintext in the state file, so the control that matters is an encrypted, access-controlled backend."
  value       = true
}

output "tags" {
  description = "The tags applied to the Bastion Host. Metadata only: nothing in Azure reads a tag to decide who may open a session through this host."
  value       = azurerm_bastion_host.this.tags
}
