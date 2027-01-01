output "alias_names" {
  description = "Map of key name to its alias."
  value       = module.kms.alias_names
}

# Sensitive, as are those below, because an ARN carries the account id.
output "aliases" {
  description = "Every alias, with the key it points at."
  value       = module.kms.aliases
  sensitive   = true
}

output "arns" {
  description = "Map of key name to ARN."
  value       = module.kms.arns
  sensitive   = true
}

output "data_key_name" {
  description = "Name of the key that the decrypter role decrypts with."
  value       = local.key_name
}

output "decrypt_policy_json_by_key" {
  description = "Map of key name to the IAM policy of whoever decrypts with that key."
  value       = module.kms.decrypt_policy_json_by_key
  sensitive   = true
}

output "decrypter_role_name" {
  description = "Name of the role that holds the decrypt policy of the first key and nothing else."
  value       = local.decrypter_role
}

output "logs_key_name" {
  description = "Name of the key that CloudWatch Logs uses, which the decrypter role cannot use."
  value       = local.logs_key_name
}

output "rotation_enabled" {
  description = "Map of key name to whether the key rotates."
  value       = module.kms.rotation_enabled
}
