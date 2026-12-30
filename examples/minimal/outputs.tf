output "alias_names" {
  description = "Map of key name to its alias."
  value       = module.kms.alias_names
}

output "arns" {
  description = "Map of key name to ARN."
  value       = module.kms.arns
}
