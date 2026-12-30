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
