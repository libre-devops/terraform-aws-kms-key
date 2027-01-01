# KMS keys keyed by name, with secure defaults: yearly rotation on for the keys that can rotate, the
# longest deletion window (30 days), and the policy lockout safety check left on. A key has no name
# of its own in AWS, so the map key becomes its alias (alias/<name>).
#
# A key with no policy input gets the policy AWS writes itself, which lets the account decide who
# uses the key through IAM. policy_statements adds to that one, for what IAM cannot grant (an AWS
# service or another account); policy replaces it whole. The module also writes the IAM policies of
# whoever uses a key.

# Read only when a policy is built here, so a key without policy_statements asks AWS nothing.
data "aws_caller_identity" "current" {
  count = anytrue([for key in values(var.kms_keys) : length(key.policy_statements) > 0]) ? 1 : 0
}

data "aws_partition" "current" {}

locals {
  # Only a symmetric encryption key whose material AWS KMS made and holds can rotate.
  can_rotate = {
    for name, key in var.kms_keys : name => (
      key.customer_master_key_spec == "SYMMETRIC_DEFAULT" && key.key_usage == "ENCRYPT_DECRYPT" &&
      key.custom_key_store_id == null && key.xks_key_id == null
    )
  }
  rotates = { for name, key in var.kms_keys : name => coalesce(key.enable_key_rotation, local.can_rotate[name]) }

  # Every alias of every key, keyed "<key name>|<alias>". The key's own name is always one of them.
  aliases = merge([
    for name, key in var.kms_keys : {
      for alias in distinct(concat([name], key.aliases)) : "${name}|${alias}" => {
        key_name = name
        alias    = alias
      }
    }
  ]...)

  # The statement AWS writes into a key policy by default: the account decides, through IAM.
  account_root_arn = length(data.aws_caller_identity.current) == 0 ? null : "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current[0].account_id}:root"
  account_statement = {
    Sid       = "EnableIamPolicies"
    Effect    = "Allow"
    Principal = { AWS = local.account_root_arn }
    Action    = "kms:*"
    Resource  = "*"
  }

  # Keys whose policy the module writes: the account statement, then the caller's statements.
  built_policies = {
    for name, key in var.kms_keys : name => jsonencode({
      Version = "2012-10-17"
      Statement = concat([local.account_statement], [
        for s in key.policy_statements : merge(
          s.sid == null ? {} : { Sid = s.sid },
          { Effect = s.effect },
          # IAM writes "everyone" as the string "*", not as a kind of principal.
          anytrue([for p in s.principals : p.type == "*"]) ? { Principal = "*" } : {},
          anytrue([for p in s.principals : p.type == "*"]) ? {} : {
            Principal = {
              for type in distinct(s.principals[*].type) : type => flatten([for p in s.principals : p.identifiers if p.type == type])
            }
          },
          {
            Action   = s.actions
            Resource = s.resources
          },
          length(s.conditions) == 0 ? {} : {
            Condition = {
              for test in distinct(s.conditions[*].test) : test => {
                for variable, values in { for c in s.conditions : c.variable => c.values... if c.test == test } : variable => flatten(values)
              }
            }
          }
        )
      ])
    }) if length(key.policy_statements) > 0
  }

  # What the holder of a key's use policy may do with it, for the keys that encrypt. Only a symmetric
  # key makes data keys, which is how a service or the AWS Encryption SDK encrypts.
  use_actions = {
    for name, key in var.kms_keys : name => concat(
      ["kms:Decrypt", "kms:Encrypt"],
      key.customer_master_key_spec == "SYMMETRIC_DEFAULT" ? ["kms:GenerateDataKey"] : []
    ) if key.key_usage == "ENCRYPT_DECRYPT"
  }
}

resource "aws_kms_key" "this" {
  for_each = var.kms_keys

  region = var.region
  tags   = merge(var.tags, each.value.tags)

  description              = each.value.description
  key_usage                = each.value.key_usage
  customer_master_key_spec = each.value.customer_master_key_spec
  multi_region             = each.value.multi_region
  is_enabled               = each.value.is_enabled

  enable_key_rotation     = local.rotates[each.key]
  rotation_period_in_days = local.rotates[each.key] ? each.value.rotation_period_in_days : null
  deletion_window_in_days = each.value.deletion_window_in_days

  policy                             = length(each.value.policy_statements) > 0 ? local.built_policies[each.key] : each.value.policy
  bypass_policy_lockout_safety_check = each.value.bypass_policy_lockout_safety_check

  custom_key_store_id = each.value.custom_key_store_id
  xks_key_id          = each.value.xks_key_id

  timeouts {
    create = each.value.timeouts.create
  }
}

# name_prefix is left out: the alias is the key's name here, so it is always given in full.
resource "aws_kms_alias" "this" {
  for_each = local.aliases

  region        = var.region
  name          = "alias/${each.value.alias}"
  target_key_id = aws_kms_key.this[each.value.key_name].key_id
}
