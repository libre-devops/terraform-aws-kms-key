output "alias_names" {
  description = "Map of key name to its alias."
  value       = module.kms.alias_names
}

output "aliases" {
  description = "Every alias, with the key it points at."
  value       = module.kms.aliases
}

output "arns" {
  description = "Map of key name to ARN."
  value       = module.kms.arns
}

output "rotation_enabled" {
  description = "Map of key name to whether the key rotates."
  value       = module.kms.rotation_enabled
}
