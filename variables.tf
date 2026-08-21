# -----------------------------------------------------------------------------
# Primary identity
# -----------------------------------------------------------------------------

variable "name" {
  description = <<-EOT
    The name of the Bastion Host. Must be unique within the resource group.

    FORCE-NEW. `name` is one of the two components of the Bastion Host's Azure
    Resource ID
    (/subscriptions/.../resourceGroups/<rg>/providers/Microsoft.Network/bastionHosts/<name>),
    so renaming is a destroy-and-recreate. That is not a cosmetic replacement:
    while the replacement is in flight there is no management path to the
    private VMs this Bastion fronts, and the platform-assigned `dns_name`
    changes.

    Shape enforced by the provider's own name validator, mirrored here so the
    error arrives at the module boundary naming the module variable:
      - 3 to 80 characters. The provider's regex is
        first-char + one-or-more middle chars + last-char, so despite the
        provider's separate "cannot be less than 1 characters" check the
        regex itself makes 3 the true minimum.
      - Must begin with a letter or digit.
      - Must end with a letter, digit, or underscore (NOT a period or hyphen).
      - May otherwise contain letters, digits, underscores, periods, hyphens.
  EOT
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]+[A-Za-z0-9_]$", var.name))
    error_message = "name must begin with a letter or digit, end with a letter, digit or underscore, and contain only letters, digits, underscores, periods or hyphens (minimum 3 characters)."
  }

  validation {
    condition     = length(var.name) <= 80
    error_message = "name must be 80 characters or fewer."
  }
}

# -----------------------------------------------------------------------------
# Required placement
# -----------------------------------------------------------------------------

variable "resource_group_name" {
  description = <<-EOT
    The name of the resource group in which to create the Bastion Host. The
    resource group must already exist; this module does not create it.

    FORCE-NEW. `resource_group_name` is the other component of the Bastion
    Host's Resource ID, so moving the Bastion between resource groups is a
    destroy-and-recreate rather than a move.

    Pass the resource-group name, not its Resource ID. The two are easy to
    confuse when wiring modules together, so the probable mistake (a value
    beginning with /subscriptions/) is rejected here with a message that says
    which field to use instead.
  EOT
  type        = string

  validation {
    condition     = !startswith(var.resource_group_name, "/")
    error_message = "resource_group_name must be a resource group NAME, not a Resource ID. Pass the sibling resource-group module's `name` output, not its `id`."
  }

  validation {
    condition     = length(var.resource_group_name) > 0
    error_message = "resource_group_name must not be empty."
  }
}

variable "location" {
  description = <<-EOT
    The Azure region in which to create the Bastion Host (for example
    "eastus", "eastus2", "westus2", "centralus").

    FORCE-NEW. The region is fixed at creation; changing it replaces the
    Bastion Host.

    The provider normalizes this value (it accepts "East US" and "eastus"
    alike and stores the normalized form), so no casing or spacing rule is
    enforced here - enforcing one would reject input the provider accepts.
    Only the probable mistake of passing a Resource ID is rejected.

    Region availability is NOT something this module can see. Not every region
    offers every SKU, and Availability Zones (see `zones`) exist only in a
    subset of regions. Confirm regional support for the SKU and zones you
    intend to use before applying; a mismatch surfaces as an apply-time error
    from Azure, never at plan.
  EOT
  type        = string

  validation {
    condition     = length(var.location) > 0 && !startswith(var.location, "/")
    error_message = "location must be a non-empty Azure region name (for example \"eastus\"), not a Resource ID."
  }
}

# -----------------------------------------------------------------------------
# SKU
#
# This variable carries every cross-field check in the module. A Terraform
# validation condition may reference other variables, but two variables that
# validate each other form a cycle and are rejected - so the SKU/feature
# pairings are PLACED here, on `sku`, referencing the feature variables
# one-directionally. None of those variables references `sku` in return.
# -----------------------------------------------------------------------------

variable "sku" {
  description = <<-EOT
    The SKU of the Bastion Host. One of "Developer", "Basic", "Standard",
    "Premium" - case-sensitive, because the provider validates this field with
    a case-sensitive membership test.

    Defaults to "Standard": this module suite's production baseline, since it
    unlocks the auditable / native-client feature set (native-client tunneling,
    IP Connect, host scaling) while keeping every one of those features off
    until the caller opts in. NOTE that the PROVIDER's own default is "Basic";
    this module deliberately differs, so an empty call gets the more capable
    tier rather than the cheaper one.

    SKU DIRECTION IS ASYMMETRIC. Upgrading (Developer -> Basic -> Standard ->
    Premium) is an in-place update. DOWNGRADING forces replacement: the
    provider ranks the four SKUs by weight and marks the field force-new only
    when the new weight is lower. Azure itself does not support downgrading a
    Bastion at all, so Terraform expresses the downgrade as a destroy and
    recreate.

    BINDING DIFFERS BY SKU:
      - "Developer" binds to a VNet via `virtual_network_id` and needs no
        AzureBastionSubnet and no public IP. The provider REQUIRES
        `virtual_network_id` for this SKU and REJECTS it for every other SKU.
      - "Basic" and "Standard" require `ip_configuration` AND a non-null
        `ip_configuration.public_ip_address_id`. This one pairing is checked by
        the provider during PLAN.
      - "Premium" may omit `public_ip_address_id`, in which case Azure deploys
        the Bastion in PRIVATE-ONLY mode and the computed `private_only_enabled`
        attribute becomes true. This is silent: nothing in the plan announces
        it. The module reports it on the `private_only_deployment_expected`
        output.

    THE FEATURE GATES ARE APPLY-TIME IN THE PROVIDER, NOT PLAN-TIME. The
    provider checks the SKU/feature pairings below inside its create and update
    functions, not in a plan-time diff customization, so a mismatched call
    PLANS CLEANLY AND THEN FAILS PARTWAY THROUGH APPLY. The module places those
    same checks here so they fire at plan instead, quoting the provider's own
    wording:
      - `file_copy_enabled`, `ip_connect_enabled`, `kerberos_enabled`,
        `shareable_link_enabled`, `tunneling_enabled` require Standard or
        Premium.
      - `session_recording_enabled` requires Premium.
      - `scale_units` above 2 requires Standard or Premium.
  EOT
  type        = string
  default     = "Standard"

  validation {
    condition     = contains(["Developer", "Basic", "Standard", "Premium"], var.sku)
    error_message = "sku must be exactly one of: Developer, Basic, Standard, Premium. The provider compares this value case-sensitively, so \"standard\" is rejected where \"Standard\" is accepted."
  }

  validation {
    condition = !contains(["Basic", "Standard"], var.sku) || (
      var.ip_configuration != null && try(var.ip_configuration.public_ip_address_id, null) != null
    )
    error_message = "sku \"Basic\" and \"Standard\" require an `ip_configuration` block carrying a non-null `public_ip_address_id`. The provider rejects the plan with \"`ip_configuration` with `public_ip_address_id` is required when `sku` is `Basic` or `Standard`\". Supply a Standard-SKU, static public IP, or use sku = \"Premium\" for a private-only deployment."
  }

  validation {
    condition     = var.sku != "Developer" || var.virtual_network_id != null
    error_message = "sku \"Developer\" requires `virtual_network_id`. The provider fails the apply with \"`virtual_network_id` is required when `sku` is `Developer`\"."
  }

  validation {
    condition     = var.sku == "Developer" || var.virtual_network_id == null
    error_message = "`virtual_network_id` is only supported when sku is \"Developer\"; the provider rejects it on every other SKU. Remove `virtual_network_id` from the module call, or set sku = \"Developer\"."
  }

  validation {
    condition = contains(["Standard", "Premium"], var.sku) || !anytrue([
      var.file_copy_enabled,
      var.ip_connect_enabled,
      var.kerberos_enabled,
      var.shareable_link_enabled,
      var.tunneling_enabled,
    ])
    error_message = "file_copy_enabled, ip_connect_enabled, kerberos_enabled, shareable_link_enabled and tunneling_enabled are only supported when sku is \"Standard\" or \"Premium\". The provider enforces this during APPLY, not plan, so leaving it unchecked means a clean plan followed by a failed apply. Raise the sku or clear the flag."
  }

  validation {
    condition     = var.sku == "Premium" || !var.session_recording_enabled
    error_message = "session_recording_enabled is only supported when sku is \"Premium\". The provider enforces this during APPLY, not plan."
  }

  validation {
    condition     = var.scale_units <= 2 || contains(["Standard", "Premium"], var.sku)
    error_message = "scale_units above 2 requires sku \"Standard\" or \"Premium\"; the provider reports \"`scale_units` is always `2` when `sku` is `Basic`\" and applies the same restriction to \"Developer\". Leave scale_units at its default of 2, or raise the sku."
  }
}

# -----------------------------------------------------------------------------
# Binding: ip_configuration (Basic / Standard / Premium) or virtual_network_id
# (Developer). The provider declares NO ConflictsWith between the two - see the
# note on `virtual_network_id`.
# -----------------------------------------------------------------------------

variable "ip_configuration" {
  description = <<-EOT
    The subnet and public-IP binding for a Basic / Standard / Premium Bastion
    Host. Omit it (leave null) for the "Developer" SKU, which binds to a VNet
    via `virtual_network_id` instead.

    THE WHOLE BLOCK IS FORCE-NEW, field by field. `name`, `subnet_id` and
    `public_ip_address_id` each carry force-new independently, and the block
    itself is force-new as a list, so any edit here destroys and recreates the
    Bastion Host - and with it the only management path to the VMs behind it.

      name                 = Name of the IP configuration. Same character rules
                             as the Bastion Host name: 3-80 chars, begins with
                             a letter or digit, ends with a letter, digit or
                             underscore, otherwise letters/digits/underscore/
                             period/hyphen.
      subnet_id            = Resource ID of the hosting subnet. THE SUBNET MUST
                             BE NAMED EXACTLY "AzureBastionSubnet". This is
                             enforced by the provider itself, at plan time, by
                             a schema validator that parses the ID and compares
                             the subnet name - it is not merely an Azure-side
                             rule, and it is case-sensitive. Mirrored below.
      public_ip_address_id = Resource ID of a Standard-SKU, STATIC public IP in
                             the same region. Required for Basic and Standard
                             (checked on `sku`). Optional for Premium, where
                             omitting it selects private-only deployment.
                             Optional and meaningless for Developer.

    WHAT THE PROVIDER DOES NOT CHECK: the subnet's PREFIX SIZE. Azure requires
    AzureBastionSubnet to be /26 or larger for any Bastion deployed on or after
    2 November 2021 (subnets created at /27 before that date keep working).
    Neither the module nor the provider can see the subnet's prefix - the
    module holds only an ID - so a /27 subnet plans cleanly and fails at apply.
    The module reports this on the `subnet_prefix_size_checked_by_azure_only`
    output rather than pretending to a check it cannot perform. Azure also
    requires the subnet to be dedicated (no other resources, no UDR) and to sit
    in the same VNet and resource group as the Bastion Host; none of that is
    visible from an ID either.

    This module never creates, resizes or renames the subnet. It consumes it by
    ID from the sibling virtual-network module.
  EOT
  type = object({
    name                 = string
    subnet_id            = string
    public_ip_address_id = optional(string)
  })
  default = null

  validation {
    condition     = var.ip_configuration == null || can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]+[A-Za-z0-9_]$", try(var.ip_configuration.name, "")))
    error_message = "ip_configuration.name must begin with a letter or digit, end with a letter, digit or underscore, and contain only letters, digits, underscores, periods or hyphens (minimum 3 characters)."
  }

  validation {
    condition = var.ip_configuration == null || can(regex(
      "^(?i:/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft[.]Network/virtualNetworks/[^/]+/subnets/)AzureBastionSubnet$",
    try(var.ip_configuration.subnet_id, "")))
    error_message = "ip_configuration.subnet_id must be the Resource ID of a subnet named exactly \"AzureBastionSubnet\" (.../virtualNetworks/<vnet>/subnets/AzureBastionSubnet). The provider applies the same check and reports \"the name of the Subnet must be exactly 'AzureBastionSubnet' to be used for the Azure Bastion Host resource\". The name is case-sensitive; \"azurebastionsubnet\" and \"BastionSubnet\" are both rejected."
  }

  validation {
    condition = var.ip_configuration == null || try(var.ip_configuration.public_ip_address_id, null) == null || can(regex(
      "^(?i:/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft[.]Network/publicIPAddresses/)[^/]+$",
    var.ip_configuration.public_ip_address_id))
    error_message = "ip_configuration.public_ip_address_id must be a Public IP Address Resource ID (.../providers/Microsoft.Network/publicIPAddresses/<name>). Pass the sibling public-ip module's `id` output. The SKU and allocation method of that IP (Standard and Static are both required by Azure) are not visible from the ID and are not checked here."
  }
}

variable "virtual_network_id" {
  description = <<-EOT
    The Resource ID of the Virtual Network for a "Developer" SKU Bastion Host.
    Leave null for Basic / Standard / Premium.

    FORCE-NEW.

    THE PROVIDER DECLARES NO MUTUAL EXCLUSION between this field and
    `ip_configuration` - there is no ConflictsWith, no ExactlyOneOf, and no
    plan-time diff check covering the pair. What the provider actually enforces
    is one-sided and lives in its create function: `virtual_network_id` is
    REQUIRED when sku is "Developer" and REJECTED when it is not. Setting both
    fields on a Developer Bastion draws no complaint from Terraform at all;
    only Azure would object. Both directions of the real rule are checked on
    `sku` in this module, so they fire at plan.

    One further gap worth knowing: the provider validates this field only on
    CREATE, never on update. Because upgrading a SKU is an in-place update, a
    Developer Bastion moved up to Standard while this field is still set
    produces no provider error on the SKU change itself. The check placed on
    `sku` closes that gap too.
  EOT
  type        = string
  default     = null

  validation {
    condition = var.virtual_network_id == null || can(regex(
      "^(?i:/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft[.]Network/virtualNetworks/)[^/]+$",
    var.virtual_network_id))
    error_message = "virtual_network_id must be a Virtual Network Resource ID (.../providers/Microsoft.Network/virtualNetworks/<name>) and nothing deeper - a subnet ID is rejected. Pass the sibling virtual-network module's `id` output."
  }
}

# -----------------------------------------------------------------------------
# Feature toggles
#
# Every exposure / convenience feature is closed by default; each is a caller
# opt-in. The SKU each one requires is checked on `sku`, not here, because a
# validation may not create a cycle between two variables.
# -----------------------------------------------------------------------------

variable "copy_paste_enabled" {
  description = <<-EOT
    Whether clipboard copy/paste is available inside web-based Bastion
    sessions. Defaults to true, matching both the provider default and the
    behaviour an operator expects from an interactive session.

    This is the one feature in this module that defaults OPEN. It does so
    deliberately: copy/paste is the baseline behaviour of every Bastion SKU
    including Developer and Basic, and defaulting it closed would make the
    empty call behave unlike the service everywhere else. Set it to false where
    data-loss policy requires clipboard transfer out of the session to be
    blocked. The module reports the resulting posture on the
    `clipboard_transfer_permitted` output so a reviewer does not have to infer
    it from a double negative - the provider stores this field inverted, as
    `disableCopyPaste`, and only sends it when the value is false.

    Not force-new; changing it is an in-place update. Note that DISABLING
    copy/paste is itself a Standard/Premium capability in the Azure feature
    matrix even though the provider applies no SKU gate to this particular
    field, so on Basic or Developer a false value may not take effect.
  EOT
  type        = bool
  default     = true
}

variable "file_copy_enabled" {
  description = <<-EOT
    Whether file upload/download between the operator's machine and the target
    VM is available within a session. Defaults to false - this is a data-egress
    path, and it is a caller opt-in.

    REQUIRES sku "Standard" or "Premium". The provider enforces this in its
    create AND update functions, which means the check runs during APPLY: a
    Basic Bastion with this flag set produces a clean plan and then the error
    "`file_copy_enabled` is only supported when `sku` is `Standard` or
    `Premium`" partway through apply. The module places the same check on `sku`
    so it fires at plan instead.

    Not force-new; changing it is an in-place update.
  EOT
  type        = bool
  default     = false
}

variable "ip_connect_enabled" {
  description = <<-EOT
    Whether operators may connect to a target by private IP address rather than
    by selecting an Azure VM resource. Defaults to false.

    This widens reach rather than permissions: it lets a session target any
    reachable private address - a peered VNet, an on-premises host over a
    gateway - not only VMs in the Bastion's own VNet, and those targets are
    ones Azure RBAC on the VM resource does not describe. Enable it knowing
    that the set of things reachable through this Bastion is then defined by
    routing, not by the resource graph.

    REQUIRES sku "Standard" or "Premium", enforced by the provider at APPLY
    time (create and update), mirrored onto `sku` here so it fires at plan.

    Not force-new; changing it is an in-place update.
  EOT
  type        = bool
  default     = false
}

variable "shareable_link_enabled" {
  description = <<-EOT
    Whether users may generate a shareable URL that grants session access to a
    target. Defaults to false.

    This is the widest of the feature toggles. A shareable link lets a
    recipient reach the target WITHOUT signing in to the Azure portal, which
    means the access is no longer gated by the Entra sign-in and Conditional
    Access policy the rest of the path depends on. The link is the credential.
    The module reports the resulting posture on the
    `reachable_without_portal_signin` output because that consequence is not
    visible from the field name.

    REQUIRES sku "Standard" or "Premium", enforced by the provider at APPLY
    time (create and update), mirrored onto `sku` here so it fires at plan.

    Not force-new; changing it is an in-place update. Turning it off does not
    by itself revoke links already handed out - treat revocation as an
    operational task, not a Terraform one.
  EOT
  type        = bool
  default     = false
}

variable "tunneling_enabled" {
  description = <<-EOT
    Whether native-client tunneling is available - `az network bastion tunnel`
    and native RDP/SSH clients reaching the target through the Bastion rather
    than through the browser. Defaults to false.

    Worth understanding before enabling: a tunnel carries an arbitrary TCP
    stream to the target's port, so the session is no longer confined to what
    the browser client offers, and the file-transfer and clipboard controls
    that apply to the web client do not describe what a native client can do
    through the tunnel.

    REQUIRES sku "Standard" or "Premium", enforced by the provider at APPLY
    time (create and update), mirrored onto `sku` here so it fires at plan.

    Not force-new; changing it is an in-place update.
  EOT
  type        = bool
  default     = false
}

variable "kerberos_enabled" {
  description = <<-EOT
    Whether Kerberos authentication is available for sessions to domain-joined
    targets. Defaults to false.

    Enabling this is not sufficient on its own: Kerberos also requires the
    target VNet's DNS to resolve the domain controllers and the domain to be
    reachable from the Bastion subnet. Neither condition is visible to
    Terraform, so a true value here plans and applies cleanly and then fails at
    connection time if the network side is not in place.

    REQUIRES sku "Standard" or "Premium", enforced by the provider at APPLY
    time (create and update), mirrored onto `sku` here so it fires at plan.

    Not force-new; changing it is an in-place update.
  EOT
  type        = bool
  default     = false
}

variable "session_recording_enabled" {
  description = <<-EOT
    Whether Bastion records administrative sessions. Defaults to false, as a
    caller opt-in - but note that unlike the other toggles this one is a
    CONTROL rather than a relaxation. Leaving it off means administrative
    access to production VMs is unrecorded, which is usually the thing a
    regulated environment wants evidence of. The module reports the outcome on
    the `sessions_are_recorded` output.

    REQUIRES sku "Premium" - no other SKU. The provider enforces this in its
    create AND update functions, so it is an APPLY-time failure, not a plan
    one; the module places the check on `sku`.

    Not force-new; changing it is an in-place update. Recording begins with new
    sessions - enabling it does not produce evidence about sessions that have
    already happened.
  EOT
  type        = bool
  default     = false
}

variable "scale_units" {
  description = <<-EOT
    The number of scale units (host instances) backing the Bastion Host.
    A whole number between 2 and 50; defaults to 2, the provider default and
    the only value every SKU accepts.

    Scale units set concurrent-session capacity. Raising them is how a Bastion
    serves more simultaneous operators; the ceiling is 50.

    ONLY ADJUSTABLE ON Standard AND Premium. On Basic the value is always 2,
    and the provider applies the same restriction to Developer. The provider
    permits the DEFAULT value of 2 on every SKU and only errors when the value
    EXCEEDS 2 on a SKU that cannot scale - so leaving this field alone is
    always safe. That check runs inside create and update, at APPLY time, and
    is mirrored onto `sku` here.

    Not force-new; raising or lowering scale units is an in-place update.

    A capacity limit the module cannot see: host scaling draws addresses from
    AzureBastionSubnet, so a subnet at the /26 minimum caps how far this can
    usefully be raised. The module holds only a subnet ID and cannot read its
    prefix.
  EOT
  type        = number
  default     = 2

  validation {
    condition     = var.scale_units >= 2 && var.scale_units <= 50 && floor(var.scale_units) == var.scale_units
    error_message = "scale_units must be a whole number between 2 and 50 inclusive; the provider validates the same range."
  }
}

variable "zones" {
  description = <<-EOT
    The Availability Zones across which to place the Bastion Host, for example
    ["1", "2", "3"]. Defaults to [] - no zone pinning, which lets the platform
    place the host and is the only value guaranteed to work in every region.

    FORCE-NEW. Zone placement is fixed at creation; changing this set destroys
    and recreates the Bastion Host and with it the management path to the VMs
    behind it.

    NOT EVERY REGION OFFERS ZONES, and the module cannot see which do. A zone
    value a region does not support is an apply-time rejection from Azure, not
    a plan error. Azure also expects the associated public IP's zones to be
    compatible with the Bastion's - a constraint spanning two resources that
    this module, holding only the IP's Resource ID, cannot verify. Confirm
    both before setting this.

    No membership check is applied to the individual values here. The provider
    validates only that each entry is a non-empty string, and the set of legal
    zone names is region-dependent, so an enum would risk rejecting legal
    input.
  EOT
  type        = set(string)
  default     = []

  validation {
    condition     = alltrue([for z in var.zones : length(trimspace(z)) > 0])
    error_message = "Each entry in zones must be a non-empty string (the provider applies the same check). Use zone numbers as strings, for example [\"1\", \"2\", \"3\"]."
  }
}

# -----------------------------------------------------------------------------
# Universal tail
# -----------------------------------------------------------------------------

variable "tags" {
  description = <<-EOT
    Tags to apply to the Bastion Host, as a map of string to string. Defaults
    to {}.

    `tags` here carries the ordinary Azure meaning - a map of key/value
    metadata - and is not force-new; changing tags is an in-place update.

    Tags are metadata, not a control. Nothing in Azure reads a tag to decide
    who may open a session through this Bastion.
  EOT
  type        = map(string)
  default     = {}
}

variable "timeouts" {
  description = <<-EOT
    Optional per-operation timeouts, each a Go duration string such as "30m"
    or "1h". Any field left null uses the provider default: 30 minutes for
    create, update and delete, 5 minutes for read.

    A longer create timeout is the usual need - Bastion provisioning is one of
    the slower Azure networking operations, and a force-new change runs a
    delete and a create back to back.

      create = time allowed for creation
      read   = time allowed for a read/refresh
      update = time allowed for an in-place update
      delete = time allowed for deletion

    All four operations exist on this resource, so all four fields are
    meaningful. Be aware that Terraform's object type conversion SILENTLY
    DISCARDS keys this schema does not declare: a fifth key is dropped with no
    error at all, which is the one input mistake in this module that produces
    no signal.
  EOT
  type = object({
    create = optional(string)
    read   = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}
