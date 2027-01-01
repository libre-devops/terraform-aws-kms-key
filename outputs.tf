output "alias_arns" {
  description = "Map of key name to the ARN of its own alias (alias/<name>)."
  value       = { for name in keys(var.kms_keys) : name => aws_kms_alias.this["${name}|${name}"].arn }
}

output "alias_names" {
  description = "Map of key name to its own alias name (alias/<name>), which other resources accept in place of the key id."
  value       = { for name in keys(var.kms_keys) : name => aws_kms_alias.this["${name}|${name}"].name }
}

output "aliases" {
  description = "Every alias, keyed \"<key name>|<alias>\", with its name, ARN and the key it points at."
  value = {
    for k, v in aws_kms_alias.this : k => {
      name     = v.name
      arn      = v.arn
      key_name = local.aliases[k].key_name
    }
  }
}

output "arns" {
  description = "Map of key name to the key's ARN. This is what other modules take as a KMS key."
  value       = { for k, v in aws_kms_key.this : k => v.arn }
}

# Here and in use_policy_json_by_key, jsonencode is never null, even when the ARN is not known until
# apply, so another module can tell at plan that it was given a policy.
output "decrypt_policy_json_by_key" {
  description = "Map of key name to an IAM policy, as JSON, that lets its holder decrypt with that key only. It does not encrypt. It is worth what the key's policy leaves to IAM: all of it with the default policy and with policy_statements, and with a policy of your own only what that policy gives the account. Only for keys with key_usage ENCRYPT_DECRYPT. Known after the first apply."
  value = {
    for name in keys(local.use_actions) : name => jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid      = "DecryptWithKey"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = [aws_kms_key.this[name].arn]
      }]
    })
  }
}

output "key_ids" {
  description = "Map of key name to the key id."
  value       = { for k, v in aws_kms_key.this : k => v.key_id }
}

output "kms_keys" {
  description = "The full aws_kms_key resources, keyed by name."
  value       = aws_kms_key.this
}

output "regions" {
  description = "Map of key name to the region it is in."
  value       = { for k, v in aws_kms_key.this : k => v.region }
}

output "rotation_enabled" {
  description = "Map of key name to whether the key rotates."
  value       = { for k, v in aws_kms_key.this : k => v.enable_key_rotation }
}

output "tags" {
  description = "Map of key name to its tags."
  value       = { for k, v in aws_kms_key.this : k => v.tags }
}

output "use_policy_json_by_key" {
  description = "Map of key name to an IAM policy, as JSON, that lets its holder encrypt and decrypt with that key only, and make data keys with it when it is symmetric. It does not manage the key, re-encrypt or create grants. It is worth what the key's policy leaves to IAM: all of it with the default policy and with policy_statements, and with a policy of your own only what that policy gives the account. Only for keys with key_usage ENCRYPT_DECRYPT. Known after the first apply."
  value = {
    for name, actions in local.use_actions : name => jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid      = "UseKey"
        Effect   = "Allow"
        Action   = actions
        Resource = [aws_kms_key.this[name].arn]
      }]
    })
  }
}
