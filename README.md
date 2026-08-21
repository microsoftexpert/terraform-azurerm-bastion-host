# ☁️ Azure **Bastion Host** Terraform Module

> A hardened, standalone Terraform module for `azurerm_bastion_host` — managed, TLS-fronted RDP/SSH into your VMs with no public IPs on the targets. Targets `hashicorp/azurerm ~> 4.0`.

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D%201.12.0-7B42BC?logo=terraform&logoColor=white)](https://developer.hashicorp.com/terraform)
[![azurerm](https://img.shields.io/badge/azurerm-~%3E%204.0-0078D4?logo=microsoftazure&logoColor=white)](https://registry.terraform.io/providers/hashicorp/azurerm/latest)
[![Module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)](#)
[![Type](https://img.shields.io/badge/type-standalone-8957E5)](#)
[![Resources](https://img.shields.io/badge/main.tf-1%20resource%20%C2%B7%202%20dynamic%20blocks-2E7D32)](#)

---

## 🧩 Overview

This module manages a single **Azure Bastion Host** and nothing else — a clean primitive you wire into a composition.

- 🛡️ Provisions `azurerm_bastion_host.this` as the managed jump service for RDP/SSH.
- 🎚️ Exposes every SKU — `Developer`, `Basic`, `Standard`, `Premium` — with `Standard` as the secure default.
- 🔒 Keeps every convenience/exposure feature (file copy, IP connect, shareable link, native-client tunneling, Kerberos, session recording) **off** until you opt in.
- 🌐 Renders the `ip_configuration` block dynamically, binding the Bastion to your `AzureBastionSubnet` and a Standard public IP.
- 🧭 Emits the resource `id`, `name`, and platform-assigned `dns_name` for downstream wiring.
- 🏷️ Carries the universal `tags` + `timeouts` tail.

> 💡 **Why it matters:** A Bastion Host removes the need for public IPs, open RDP/SSH ports, and jump-box VMs. Browser and native clients reach private VMs over TLS 443 through the Azure backbone, so the attack surface that management access usually opens simply is not there. Getting its defaults right — private targets, features off, an auditable SKU — is a foundational control in a regulated environment.

## ❤️ Support this project

If this module saves you time, consider supporting the work:

- ⭐ **Star** the repository — it helps others find it.
- 🤝 **Connect on LinkedIn:** [linkedin.com/in/microsoftexpert](https://linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

---

## 🗺️ Where this fits in the family

```mermaid
flowchart LR
  subgraph family["Where this fits"]
    RG["terraform-azurerm-resource-group"]
    VNET["terraform-azurerm-virtual-network<br/>AzureBastionSubnet /26+"]
    PIP["terraform-azurerm-public-ip<br/>Standard, static"]
    BASTION["terraform-azurerm-bastion-host"]
    VM["Target VMs<br/>no public IP"]
  end
  RG -->|"resource_group_name"| BASTION
  VNET -->|"subnet_id"| BASTION
  PIP -->|"public_ip_address_id"| BASTION
  BASTION -->|"RDP / SSH over TLS 443"| VM
  classDef me fill:#0078D4,stroke:#004578,color:#fff;
  classDef target fill:#004578,stroke:#004578,color:#fff;
  classDef sib fill:#eef3f8,stroke:#a9c3dd,color:#1b3a57;
  class BASTION me;
  class VM target;
  class RG,VNET,PIP sib;
```

The Bastion Host sits downstream of the resource group, the VNet's `AzureBastionSubnet`, and a Standard public IP. It is itself the secure-access mechanism, so the VMs it fronts do not need public IPs.

## 🧬 What this module builds

```mermaid
flowchart TD
  subgraph inputs["Inputs"]
    ID["name / resource_group_name / location"]
    SKU["sku (Standard default)"]
    IPC["ip_configuration<br/>name + subnet_id + public_ip_address_id"]
    FEAT["feature toggles<br/>copy_paste / file_copy / ip_connect<br/>shareable_link / tunneling / kerberos / session_recording"]
  end
  KEY["azurerm_bastion_host.this"]
  subgraph outputs["Outputs"]
    OID["id"]
    ONAME["name"]
    ODNS["dns_name (FQDN)"]
  end
  ID -->|"identity"| KEY
  SKU -->|"tier"| KEY
  IPC -->|"dynamic block"| KEY
  FEAT -->|"opt-in flags"| KEY
  KEY -->|"emits"| OID
  KEY -->|"emits"| ONAME
  KEY -->|"emits"| ODNS
  classDef me fill:#0078D4,stroke:#004578,color:#fff;
  classDef target fill:#004578,stroke:#004578,color:#fff;
  classDef sib fill:#eef3f8,stroke:#a9c3dd,color:#1b3a57;
  class KEY target;
  class ID,SKU,IPC,FEAT,OID,ONAME,ODNS sib;
```

**Resource inventory**

| Resource | Count | Role |
|---|---|---|
| `azurerm_bastion_host.this` | 1 | The keystone Bastion Host. |
| `ip_configuration` (dynamic) | 0–1 | Subnet + public-IP binding (omitted for the Developer SKU). |
| `timeouts` (dynamic) | 0–1 | Optional create/read/update/delete timeouts. |

## ✅ Provider / Versions

| Item | Value |
|---|---|
| Terraform floor | `>= 1.12.0` |
| azurerm provider | `~> 4.0` |
| Provider block | **None in this module** — the caller configures `provider "azurerm" { features {} }`, auth, subscription, and region. |

**Schema notes that bite** (verified against the live provider schema):

- 🚫 `name`, `resource_group_name`, and `location` are **immutable** — changing any forces replacement.
- 🚫 The entire `ip_configuration` block is immutable: `name`, `subnet_id`, and `public_ip_address_id` each force replacement.
- 🚫 `zones` and `virtual_network_id` are **force-new**.
- ⚠️ **Downgrading** `sku` forces replacement; upgrading is an in-place update.
- ⚠️ The hosting subnet must be named exactly `AzureBastionSubnet` -- **the provider checks that itself**, in a schema validator that rejects a wrong name at `terraform plan`, with no credentials -- and be `/26` or larger, which **only Azure checks**, at apply. Half of this rule is caught offline and half is not.
- ℹ️ `private_only_enabled` and `dns_name` are **computed** by the platform — they are not inputs; `dns_name` is emitted as an output.
- ℹ️ Feature flags are SKU-gated (see *Design Principles*); `scale_units` is fixed at `2` on the Basic SKU.

## 🔑 Required Azure RBAC Roles / Permissions

- `Network Contributor` on the target resource group (create/update/delete the Bastion Host), **or** a custom role holding `Microsoft.Network/bastionHosts/*` scoped to the resource group.
- Read on the referenced subnet and public IP (`Microsoft.Network/virtualNetworks/subnets/read`, `Microsoft.Network/publicIPAddresses/read`) so the association resolves — covered by `Network Contributor` at a shared scope, or granted explicitly for least privilege.

## Azure Prerequisites

- The `Microsoft.Network` resource provider registered on the target subscription.
- An existing resource group in a supported US Azure region.
- For Basic/Standard/Premium: an existing subnet named exactly `AzureBastionSubnet`, sized `/26` or larger, and an existing **Standard-SKU, static** public IP — both referenced by `id`.
- For the Developer SKU: an existing Virtual Network referenced by `id` (no subnet or public IP).
- The caller configures `provider "azurerm" { features {} }`, auth, subscription, and region.

## 📁 Module Structure

```
terraform-azurerm-bastion-host/
├── providers.tf     # required_version >= 1.12.0; azurerm ~> 4.0; no provider block
├── variables.tf     # deeply-typed object() schemas + tags/timeouts tail
├── main.tf          # keystone azurerm_bastion_host.this; dynamic ip_configuration + timeouts
├── outputs.tf       # id first, then name, then dns_name
├── README.md        # this document
├── SCOPE.md         # the cross-module contract
├── LICENSE          # MIT, Copyright (c) 2026 Casey Wood
└── .gitignore       # the canonical library ignore set
```

## ⚙️ Quick Start

The smallest real call: a hardened Standard Bastion bound to your `AzureBastionSubnet` and a Standard public IP.

```hcl
module "bastion" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"

  name                = "bastion-hub-eastus"
  resource_group_name = "rg-network-hub"
  location            = "eastus"

  ip_configuration = {
    name                 = "ipcfg"
    subnet_id            = var.azure_bastion_subnet_id # subnet MUST be named "AzureBastionSubnet"
    public_ip_address_id = var.bastion_public_ip_id    # Standard, static
  }

  tags = {
    environment = "prod"
    owner       = "platform-networking"
  }
}
```

> ℹ️ The caller configures the provider, authentication, subscription, and the mandatory `features {}` block:
>
> ```hcl
> provider "azurerm" {
>   features {}
> }
> ```

## 🔌 Cross-Module Contract

**Consumes**

| Input | Type | Source module |
|---|---|---|
| `resource_group_name` | `string` | `terraform-azurerm-resource-group` (`name`) |
| `location` | `string` | caller / `terraform-azurerm-resource-group` (`location`) |
| `ip_configuration.subnet_id` | `string` | `terraform-azurerm-virtual-network` (`subnet_ids["AzureBastionSubnet"]`) |
| `ip_configuration.public_ip_address_id` | `string` | `terraform-azurerm-public-ip` (`id`) |
| `virtual_network_id` (Developer SKU) | `string` | `terraform-azurerm-virtual-network` (`id`) |

**Emits**

| Output | Description | Consumed by |
|---|---|---|
| `id` | Bastion Host Resource ID (first) | diagnostics, role assignments, downstream modules |
| `name` | Bastion Host name | diagnostics / tagging conventions |
| `dns_name` | Platform-assigned FQDN | documentation / operator reference |

## 📚 Example Library

The examples below reference existing resources by ID or name rather than creating them; this module owns only
its own resource. Those references are declared inputs:

```hcl
variable "pip_eastus_id" {
  description = "id of an existing pip eastus that these examples reference but do not create."
  type        = string
}

variable "pip_westus2_id" {
  description = "id of an existing pip westus2 that these examples reference but do not create."
  type        = string
}

variable "vnet_eastus_subnet_ids" {
  description = "subnet ids of an existing vnet eastus that these examples reference but do not create."
  type        = map(string)
}

variable "vnet_westus2_subnet_ids" {
  description = "subnet ids of an existing vnet westus2 that these examples reference but do not create."
  type        = map(string)
}
```

<details><summary><strong>1 · Minimal secure Standard bastion</strong></summary>

The empty-ish call: Standard SKU, all convenience/exposure features off.

```hcl
module "bastion" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"

  name                = "bastion-hub-eastus"
  resource_group_name = "rg-network-hub"
  location            = "eastus"

  ip_configuration = {
    name                 = "ipcfg"
    subnet_id            = var.azure_bastion_subnet_id
    public_ip_address_id = var.bastion_public_ip_id
  }
}
```

> 🔒 File copy, IP connect, shareable links, tunneling, Kerberos, and session recording are all disabled by default. You reach VMs through the portal over TLS 443.
</details>

<details><summary><strong>2 · Basic SKU (cost-optimized)</strong></summary>

The Basic SKU forgoes the advanced feature set and fixes `scale_units` at 2.

```hcl
module "bastion" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"

  name                = "bastion-dev-eastus2"
  resource_group_name = "rg-dev"
  location            = "eastus2"
  sku                 = "Basic"

  ip_configuration = {
    name                 = "ipcfg"
    subnet_id            = var.azure_bastion_subnet_id
    public_ip_address_id = var.bastion_public_ip_id
  }
}
```

> ⚠️ On Basic, `scale_units` is always `2`, and `tunneling_enabled`, `ip_connect_enabled`, `file_copy_enabled`, `kerberos_enabled` and `shareable_link_enabled` all require Standard or Premium (`session_recording_enabled` requires Premium). **The provider rejects them at APPLY, not at plan** -- every one of those checks lives in the create and update functions rather than in a diff customiser, so a mismatched call produces a clean plan and fails partway through. This module mirrors the gates onto `sku` so they fire at plan instead.
</details>

<details><summary><strong>3 · Standard with additional scale units</strong></summary>

Raise host scale units for higher concurrent-session capacity.

```hcl
module "bastion" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"

  name                = "bastion-hub-eastus"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku                 = "Standard"
  scale_units         = 10

  ip_configuration = {
    name                 = "ipcfg"
    subnet_id            = var.azure_bastion_subnet_id
    public_ip_address_id = var.bastion_public_ip_id
  }
}
```

> 💡 `scale_units` accepts `2`–`50` and can only be changed on Standard or Premium.
</details>

<details><summary><strong>4 · Native-client tunneling</strong></summary>

Allow `az network bastion tunnel` and native RDP/SSH clients.

```hcl
module "bastion" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"

  name                = "bastion-hub-eastus"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku                 = "Standard"
  tunneling_enabled   = true

  ip_configuration = {
    name                 = "ipcfg"
    subnet_id            = var.azure_bastion_subnet_id
    public_ip_address_id = var.bastion_public_ip_id
  }
}
```

> 💡 Tunneling lets operators use their own SSH/RDP tooling through the Bastion instead of the browser. It requires Standard or Premium.
</details>

<details><summary><strong>5 · IP Connect</strong></summary>

Connect to a target by private IP address rather than by Azure resource.

```hcl
module "bastion" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"

  name                = "bastion-hub-eastus"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku                 = "Standard"
  ip_connect_enabled  = true

  ip_configuration = {
    name                 = "ipcfg"
    subnet_id            = var.azure_bastion_subnet_id
    public_ip_address_id = var.bastion_public_ip_id
  }
}
```

> ℹ️ IP Connect is handy for peered VNets and reachable on-prem hosts; it requires Standard or Premium.
</details>

<details><summary><strong>6 · Shareable links</strong></summary>

Permit time-boxed shareable URLs for session access.

```hcl
module "bastion" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"

  name                   = "bastion-hub-eastus"
  resource_group_name    = "rg-network-hub"
  location               = "eastus"
  sku                    = "Standard"
  shareable_link_enabled = true

  ip_configuration = {
    name                 = "ipcfg"
    subnet_id            = var.azure_bastion_subnet_id
    public_ip_address_id = var.bastion_public_ip_id
  }
}
```

> ⚠️ Shareable links widen the access surface by allowing session access without portal sign-in. Enable it only where policy allows, and pair it with tight RBAC and monitoring.
</details>

<details><summary><strong>7 · Session recording (Premium)</strong></summary>

Capture auditable recordings of Bastion sessions.

```hcl
module "bastion" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"

  name                      = "bastion-secure-eastus"
  resource_group_name       = "rg-network-hub"
  location                  = "eastus"
  sku                       = "Premium"
  session_recording_enabled = true

  ip_configuration = {
    name                 = "ipcfg"
    subnet_id            = var.azure_bastion_subnet_id
    public_ip_address_id = var.bastion_public_ip_id
  }
}
```

> 🔒 Session recording requires the Premium SKU. It is a strong control for regulated environments where administrative access must be auditable.
</details>

<details><summary><strong>8 · File copy enabled</strong></summary>

Allow file transfer within RDP/SSH sessions.

```hcl
module "bastion" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"

  name                = "bastion-ops-westus2"
  resource_group_name = "rg-ops"
  location            = "westus2"
  sku                 = "Standard"
  file_copy_enabled   = true

  ip_configuration = {
    name                 = "ipcfg"
    subnet_id            = var.azure_bastion_subnet_id
    public_ip_address_id = var.bastion_public_ip_id
  }
}
```

> ⚠️ File copy is a data-movement path — enable it only where data-loss policy permits. Requires Standard or Premium.
</details>

<details><summary><strong>9 · Kerberos authentication</strong></summary>

Enable Kerberos for domain-joined targets.

```hcl
module "bastion" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"

  name                = "bastion-hub-centralus"
  resource_group_name = "rg-network-hub"
  location            = "centralus"
  sku                 = "Standard"
  kerberos_enabled    = true

  ip_configuration = {
    name                 = "ipcfg"
    subnet_id            = var.azure_bastion_subnet_id
    public_ip_address_id = var.bastion_public_ip_id
  }
}
```

> ℹ️ Kerberos requires Standard or Premium and the appropriate DNS/domain configuration on the target network.
</details>

<details><summary><strong>10 · Zone-redundant placement</strong></summary>

Pin the Bastion across Availability Zones for resilience.

```hcl
module "bastion" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"

  name                = "bastion-hub-eastus"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]

  ip_configuration = {
    name                 = "ipcfg"
    subnet_id            = var.azure_bastion_subnet_id
    public_ip_address_id = var.bastion_public_ip_id
  }
}
```

> ⚠️ `zones` is force-new and only supported in regions that offer Availability Zones. Confirm regional support before setting it.
</details>

<details><summary><strong>11 · Hardened clipboard (copy/paste disabled)</strong></summary>

Turn off clipboard transfer entirely for the strictest data posture.

```hcl
module "bastion" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"

  name                = "bastion-secure-eastus"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku                 = "Standard"
  copy_paste_enabled  = false

  ip_configuration = {
    name                 = "ipcfg"
    subnet_id            = var.azure_bastion_subnet_id
    public_ip_address_id = var.bastion_public_ip_id
  }
}
```

> 🔒 `copy_paste_enabled` defaults to `true` (standard interactive behavior). Set it to `false` where clipboard data movement must be blocked.
</details>

<details><summary><strong>12 · Developer SKU (VNet-bound, no public IP)</strong></summary>

The lightweight Developer SKU binds directly to a VNet and takes no `ip_configuration`.

```hcl
module "bastion" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"

  name                = "bastion-dev"
  resource_group_name = "rg-dev"
  location            = "eastus"
  sku                 = "Developer"
  virtual_network_id  = var.virtual_network_id
  # no ip_configuration, no public IP, no AzureBastionSubnet
}
```

> ℹ️ `virtual_network_id` is force-new and is **required** for the Developer SKU. The provider does not declare it mutually exclusive with `ip_configuration` -- there is no `ConflictsWith` and no diff check covering the pair -- so setting both on a Developer host draws no Terraform complaint. What the provider does enforce, at create only, is that `virtual_network_id` is required for Developer and rejected otherwise. The Developer SKU is intended for lightweight, non-production access.
</details>

<details><summary><strong>13 · for_each: a bastion per hub region</strong></summary>

Fan the module out across regional hubs with a keyed map.

```hcl
locals {
  hubs = {
    eastus = {
      resource_group_name  = "rg-hub-eastus"
      subnet_id            = var.vnet_eastus_subnet_ids["AzureBastionSubnet"]
      public_ip_address_id = var.pip_eastus_id
    }
    westus2 = {
      resource_group_name  = "rg-hub-westus2"
      subnet_id            = var.vnet_westus2_subnet_ids["AzureBastionSubnet"]
      public_ip_address_id = var.pip_westus2_id
    }
  }
}

module "bastion" {
  source   = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"
  for_each = local.hubs

  name                = "bastion-hub-${each.key}"
  resource_group_name = each.value.resource_group_name
  location            = each.key
  sku                 = "Standard"

  ip_configuration = {
    name                 = "ipcfg"
    subnet_id            = each.value.subnet_id
    public_ip_address_id = each.value.public_ip_address_id
  }
}
```

> 💡 Keyed `for_each` (not `count`) keeps each regional Bastion stable when the map changes.
</details>

<details><summary><strong>14 · 🏗️ End-to-end composition</strong></summary>

Resource group → VNet with an `AzureBastionSubnet` → Standard public IP → Bastion fronting a VM that has no public IP of its own.

```hcl
provider "azurerm" {
  features {}
}

module "rg" {
  source   = "git::https://github.com/microsoftexpert/terraform-azurerm-resource-group.git?ref=v1.0.0"
  name     = "rg-network-hub"
  location = "eastus"
}

module "vnet" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-virtual-network.git?ref=v1.0.0"
  name                = "vnet-hub-eastus"
  resource_group_name = module.rg.name
  location            = module.rg.location
  address_space       = ["10.10.0.0/16"]

  subnets = {
    # The Bastion subnet MUST carry this exact name and be at least a /26.
    AzureBastionSubnet = {
      name             = "AzureBastionSubnet"
      address_prefixes = ["10.10.1.0/26"]
    }
    workload = {
      name             = "snet-workload"
      address_prefixes = ["10.10.2.0/24"]
    }
  }
}

module "bastion_pip" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-public-ip.git?ref=v1.0.0"
  name                = "pip-bastion-eastus"
  resource_group_name = module.rg.name
  location            = module.rg.location
  allocation_method   = "Static"
  sku                 = "Standard"
}

module "bastion" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-bastion-host.git?ref=v1.0.0"
  name                = "bastion-hub-eastus"
  resource_group_name = module.rg.name
  location            = module.rg.location
  sku                 = "Standard"
  tunneling_enabled   = true

  ip_configuration = {
    name                 = "ipcfg"
    subnet_id            = module.vnet.subnet_ids["AzureBastionSubnet"]
    public_ip_address_id = module.bastion_pip.id
  }

  tags = {
    environment = "prod"
    owner       = "platform-networking"
  }
}

# The target VM lives on the workload subnet with no public IP — reached only via the Bastion.
resource "azurerm_network_interface" "vm" {
  name                = "nic-app01"
  resource_group_name = module.rg.name
  location            = module.rg.location

  ip_configuration {
    name                          = "internal"
    subnet_id                     = module.vnet.subnet_ids["workload"]
    private_ip_address_allocation = "Dynamic"
    # no public_ip_address_id — access is via the Bastion only
  }
}
```

> 🔒 The workload VM has no public IP; the only management path is through the Bastion over TLS 443. This is the intended end state.
</details>

## 📥 Inputs

**Identity & placement** — `name`, `resource_group_name`, `location` (all required, all immutable).
**SKU & scale** — `sku` (default `"Standard"`), `scale_units` (default `2`), `zones` (default `[]`).
**Binding** — `ip_configuration` (Basic/Standard/Premium), `virtual_network_id` (Developer only).
**Feature toggles** — `copy_paste_enabled` (default `true`); `file_copy_enabled`, `ip_connect_enabled`, `shareable_link_enabled`, `tunneling_enabled`, `kerberos_enabled`, `session_recording_enabled` (all default `false`).
**Universal tail** — `tags`, `timeouts`.

<details><summary><strong>Full input schemas</strong></summary>

| Name | Type | Default | Description |
|---|---|---|---|
| `name` | `string` | — (required) | Bastion Host name. Immutable. |
| `resource_group_name` | `string` | — (required) | Existing resource group. Immutable. |
| `location` | `string` | — (required) | Azure region. Immutable. |
| `sku` | `string` | `"Standard"` | One of `Developer`, `Basic`, `Standard`, `Premium`. Downgrade forces new. |
| `ip_configuration` | `object` | `null` | Subnet + public-IP binding (see below). Immutable block. |
| `copy_paste_enabled` | `bool` | `true` | Clipboard transfer. |
| `file_copy_enabled` | `bool` | `false` | File transfer (Standard/Premium). |
| `ip_connect_enabled` | `bool` | `false` | Connect by private IP (Standard/Premium). |
| `shareable_link_enabled` | `bool` | `false` | Shareable session URLs (Standard/Premium). |
| `tunneling_enabled` | `bool` | `false` | Native-client tunneling (Standard/Premium). |
| `kerberos_enabled` | `bool` | `false` | Kerberos auth (Standard/Premium). |
| `session_recording_enabled` | `bool` | `false` | Session recording (Premium). |
| `scale_units` | `number` | `2` | `2`–`50`; adjustable on Standard/Premium. |
| `zones` | `set(string)` | `[]` | Availability Zones. Force-new. |
| `virtual_network_id` | `string` | `null` | Developer-SKU VNet binding; **required** for Developer and rejected on other SKUs, checked at create. Force-new. The provider declares no mutual exclusion with `ip_configuration`. |
| `tags` | `map(string)` | `{}` | Tags applied to the Bastion Host. |
| `timeouts` | `object` | `null` | `create` / `read` / `update` / `delete`. |

```hcl
# ip_configuration
object({
  name                 = string
  subnet_id            = string           # subnet MUST be named "AzureBastionSubnet", /26 or larger
  public_ip_address_id = optional(string) # Standard, static public IP
})

# timeouts
object({
  create = optional(string)
  read   = optional(string)
  update = optional(string)
  delete = optional(string)
})
```

</details>

## 🧾 Outputs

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

## 🧠 Architecture Notes

- **One keystone, no children.** This module owns exactly `azurerm_bastion_host.this`. Everything else (RG, subnet, public IP) is consumed by reference, keeping ownership boundaries clean.
- **`ip_configuration` is a `dynamic` block.** It renders only when the caller supplies the `ip_configuration` object, so a Developer-SKU call (which uses `virtual_network_id`) emits no configuration block at all. `public_ip_address_id` uses `try(..., null)` so an omitted key renders as absent, never as an error.
- **Immutability is the dominant lifecycle trap.** `name`, `resource_group_name`, `location`, the whole `ip_configuration` block, `zones`, and `virtual_network_id` are force-new. Plan carefully: a change to any of them is a destroy-and-recreate, which briefly removes your management path to private VMs.
- **SKU direction matters.** Upgrading the SKU is in-place; downgrading forces replacement. Choose the SKU deliberately.
- **The subnet name is a hard contract, and the provider enforces it.** `validate.BastionSubnetName` parses the subnet ID and requires the name to be exactly `AzureBastionSubnet`, so a wrong name fails at `terraform validate`. The `/26` minimum size is a separate matter: the provider applies no size check at all, so that one surfaces only when Azure rejects the apply. This module consumes the subnet by `id` and never manages or renames it.
- **`features {}` dependence.** The provider will not initialize without a caller-side `provider "azurerm" { features {} }` block. If the module appears not to init in isolation, that missing block is almost always the cause — it belongs to the root module, not here.

## 🧱 Design Principles

The empty call does **not** produce a resource at all: this module defaults `sku` to `Standard` while the provider defaults it to `Basic`, and both of those require an `ip_configuration` carrying a `public_ip_address_id`, which has no default. A call with neither fails at **plan**, from the provider's own diff customiser -- not at `terraform validate`, which passes. Supply an `ip_configuration`; each further relaxation below is something the caller must type.

| Concern | Secure default (empty call) | Opt-out (caller must type it) |
|---|---|---|
| SKU baseline | `sku = "Standard"` (auditable feature set) | set `"Basic"` / `"Developer"` / `"Premium"` |
| File copy | `file_copy_enabled = false` | set to `true` |
| IP connect | `ip_connect_enabled = false` | set to `true` |
| Shareable links | `shareable_link_enabled = false` | set to `true` |
| Native-client tunneling | `tunneling_enabled = false` | set to `true` |
| Kerberos | `kerberos_enabled = false` | set to `true` |
| Session recording | `session_recording_enabled = false` | set to `true` (Premium) |
| Target VM exposure | Bastion is the access path; VMs need **no public IP** | give a VM a public IP (discouraged) |

> Clipboard copy/paste defaults to `true` to match standard interactive behavior; set `copy_paste_enabled = false` to harden it.

## 🚀 Runbook

```powershell
# From the module folder (plan-only; a human applies from CI):
terraform init -backend=false
terraform validate
terraform fmt -check
```

- Pin the module by tag — `?ref=v1.0.0` — never a branch.
- No `terraform apply` runs during authoring or review; a human applies from CI against real credentials.
- The caller supplies `provider "azurerm" { features {} }` and authentication.

## 🧪 Testing

The offline proof gate exercises everything that does not require an Azure credential:

- `terraform init -backend=false` — resolves the pinned provider without configuring a backend.
- `terraform validate` — proves the configuration is type-correct against the pinned provider schema; the deeply-typed `object()` inputs surface a malformed call at parse time.
- `terraform fmt -check` — enforces canonical formatting.

- What each stage actually catches, which is not what it looks like: the `AzureBastionSubnet` **name** is a schema validator and fails at `terraform validate`, needing no credentials; the SKU-gated feature checks are **apply-time** in the provider (this module mirrors them at plan); and the subnet's `/26` minimum size, regional SKU availability and zone availability are Azure-side and reach you only at apply.

## 💬 Example Output

```text
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.

Outputs:

id       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-network-hub/providers/Microsoft.Network/bastionHosts/bastion-hub-eastus"
name     = "bastion-hub-eastus"
dns_name = "bst-3f2a7c1e-0b6d-4e2a-9c15-8a1e6f0b2d34.bastion.azure.com"
```

## 🔍 Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Subnet name error at **validate** | The hosting subnet is not named exactly `AzureBastionSubnet`. The provider's own validator catches this before any API call, with the message "the name of the Subnet ... must be exactly 'AzureBastionSubnet'". | Rename the subnet. Nothing else will do -- the name is the contract. |
| `SubnetNotFound` or a size error at **apply** | The subnet does not exist, or is smaller than `/26`. The provider applies no size check, so this one reaches Azure. | Create the subnet at `/26` or larger. |
| `Feature X is not supported for SKU Basic` | A Standard/Premium-only flag was set on Basic. | Set `sku = "Standard"` (or `"Premium"`), or remove the flag. |
| `session_recording_enabled` rejected | Session recording requires Premium. | Set `sku = "Premium"`. |
| Public IP association fails | The public IP is Basic SKU or dynamically allocated. | Use a Standard-SKU, static public IP. |
| Unexpected full replacement on a small edit | A force-new field changed (`name`, `location`, `ip_configuration.*`, `zones`, `virtual_network_id`, or a SKU downgrade). | Confirm the change is intended; force-new fields destroy and recreate the Bastion. |
| `provider not initialized` / `features` error | Caller root module is missing the `provider "azurerm" { features {} }` block. | Add `provider "azurerm" { features {} }` to the root module. |
| Both `ip_configuration` and `virtual_network_id` set | **Terraform will not complain** -- the provider declares no mutual exclusion. The create path only requires `virtual_network_id` for Developer and rejects it otherwise. | Use `ip_configuration` for Basic/Standard/Premium and `virtual_network_id` only for `sku = "Developer"`; do not rely on a check that does not exist. |

## 🔗 Related Docs

- Provider resource: [`azurerm_bastion_host`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/bastion_host)
- Azure Bastion documentation: [learn.microsoft.com/azure/bastion](https://learn.microsoft.com/azure/bastion/)
- Sibling modules: `terraform-azurerm-resource-group`, `terraform-azurerm-virtual-network`, `terraform-azurerm-public-ip`, `terraform-azurerm-network-security-group`.
- This module's `SCOPE.md` — the cross-module contract.

---

> 💙 *"Infrastructure as Code should be standardized, consistent, and secure."*
