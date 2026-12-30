variable "kms_keys" {
  description = <<-EOT
    KMS keys to create, keyed by name. A key has no name of its own in AWS, so the map key becomes
    its alias: alias/<name>. aliases adds more.

    Secure defaults: rotation on for the keys that can rotate (symmetric encryption keys that AWS
    KMS holds; AWS leaves it off), once a year unless rotation_period_in_days says otherwise (90 to
    2560), the longest deletion window (deletion_window_in_days = 30, the 7 to 30 day wait before a
    deleted key is gone for good), and bypass_policy_lockout_safety_check = false, so a policy that
    would lock the caller out of the key is refused.

    key_usage takes ENCRYPT_DECRYPT (the default), SIGN_VERIFY, GENERATE_VERIFY_MAC or
    KEY_AGREEMENT, and customer_master_key_spec the matching key spec (SYMMETRIC_DEFAULT is the
    default). Neither can change after the key is made. enable_key_rotation = true on a key that
    cannot rotate is refused at plan.

    POLICY: with neither policy input set, the key gets the policy AWS writes itself: the account
    decides who uses the key, through IAM policies. policy_statements keeps that statement and adds
    yours, for what IAM cannot grant on its own: an AWS service (CloudWatch Logs, SNS) or another
account. Each statement takes actions and principals, with optional sid, effect (Allow),
    resources (["*"], which in a key policy means this key) and conditions. A principal has a type
    (AWS, Service, Federated or CanonicalUser) and identifiers; type * with identifiers ["*"] is
    everyone, to be narrowed with conditions. policy replaces the
    whole policy with your JSON; leave the account statement in it, or only the principals it names
    can ever manage the key.

    multi_region makes a multi-Region primary key. custom_key_store_id and xks_key_id place the key
    in a custom key store. tags are added to the module's tags. timeouts sets the create timeout;
    unset uses the provider's default.
  EOT
  type = map(object({
    description              = optional(string)
    key_usage                = optional(string, "ENCRYPT_DECRYPT")
    customer_master_key_spec = optional(string, "SYMMETRIC_DEFAULT")
    multi_region             = optional(bool, false)
    is_enabled               = optional(bool, true)

    enable_key_rotation     = optional(bool)
    rotation_period_in_days = optional(number)
    deletion_window_in_days = optional(number, 30)

    policy = optional(string)
    policy_statements = optional(list(object({
      sid       = optional(string)
      effect    = optional(string, "Allow")
      actions   = list(string)
      resources = optional(list(string), ["*"])
      principals = list(object({
        type        = string
        identifiers = list(string)
      }))
      conditions = optional(list(object({
        test     = string
        variable = string
        values   = list(string)
      })), [])
    })), [])
    bypass_policy_lockout_safety_check = optional(bool, false)

    custom_key_store_id = optional(string)
    xks_key_id          = optional(string)

    aliases = optional(list(string), [])
    tags    = optional(map(string), {})

    timeouts = optional(object({
      create = optional(string)
    }), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue(flatten([
      for name, key in var.kms_keys : [for alias in concat([name], key.aliases) : can(regex("^[a-zA-Z0-9/_-]{1,250}$", alias))]
    ]))
    error_message = "Each key name and alias must be 1 to 250 letters, digits, hyphens, underscores and forward slashes. Leave out alias/: the module adds it."
  }

  validation {
    condition = alltrue(flatten([
      for name, key in var.kms_keys : [for alias in concat([name], key.aliases) : !startswith(lower(alias), "aws/") && !startswith(lower(alias), "alias/")]
    ]))
    error_message = "A key name or alias must not start with aws/, which AWS keeps for its own keys, or with alias/, which the module adds."
  }

  validation {
    condition = length(flatten([for name, key in var.kms_keys : distinct(concat([name], key.aliases))])) == length(distinct(flatten([
      for name, key in var.kms_keys : distinct(concat([name], key.aliases))
    ])))
    error_message = "An alias points at one key: the same name or alias is given for two keys."
  }

  validation {
    condition     = alltrue([for key in values(var.kms_keys) : contains(["ENCRYPT_DECRYPT", "SIGN_VERIFY", "GENERATE_VERIFY_MAC", "KEY_AGREEMENT"], key.key_usage)])
    error_message = "key_usage must be ENCRYPT_DECRYPT, SIGN_VERIFY, GENERATE_VERIFY_MAC or KEY_AGREEMENT."
  }

  validation {
    condition     = alltrue([for key in values(var.kms_keys) : key.deletion_window_in_days >= 7 && key.deletion_window_in_days <= 30])
    error_message = "deletion_window_in_days must be between 7 and 30."
  }

  validation {
    condition     = alltrue([for key in values(var.kms_keys) : key.rotation_period_in_days == null ? true : key.rotation_period_in_days >= 90 && key.rotation_period_in_days <= 2560])
    error_message = "rotation_period_in_days must be between 90 and 2560."
  }

  validation {
    condition = alltrue([
      for key in values(var.kms_keys) : key.enable_key_rotation != true ? true : (
        key.customer_master_key_spec == "SYMMETRIC_DEFAULT" && key.key_usage == "ENCRYPT_DECRYPT" &&
        key.custom_key_store_id == null && key.xks_key_id == null
      )
    ])
    error_message = "enable_key_rotation = true needs a symmetric encryption key that AWS KMS holds: SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT, and no custom key store. Leave it unset on any other key."
  }

  validation {
    condition     = alltrue([for key in values(var.kms_keys) : !(key.policy != null && length(key.policy_statements) > 0)])
    error_message = "Set policy or policy_statements on a key, not both: policy replaces the whole key policy."
  }

  validation {
    condition     = alltrue([for key in values(var.kms_keys) : key.policy == null ? true : can(jsondecode(key.policy))])
    error_message = "policy must be a JSON string (use jsonencode, or the json of an aws_iam_policy_document)."
  }

  validation {
    condition = alltrue(flatten([
      for key in values(var.kms_keys) : [for s in key.policy_statements : contains(["Allow", "Deny"], s.effect) && length(s.actions) > 0 && length(s.principals) > 0]
    ]))
    error_message = "Each policy_statements entry needs effect Allow or Deny, at least one action and at least one principal."
  }

  validation {
    condition = alltrue(flatten([
      for key in values(var.kms_keys) : [
        for s in key.policy_statements : [
          for p in s.principals : contains(["AWS", "Service", "Federated", "CanonicalUser"], p.type) || (p.type == "*" && p.identifiers == tolist(["*"]) && length(s.principals) == 1)
        ]
      ]
    ]))
    error_message = "A principal's type must be AWS, Service, Federated or CanonicalUser. For everyone, give one principal of type * with identifiers [\"*\"], and narrow it with conditions."
  }
}

variable "region" {
  description = "Region to create the keys in. Unset means the provider's region."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags to apply to the keys."
  type        = map(string)
  default     = {}
  nullable    = false
}
