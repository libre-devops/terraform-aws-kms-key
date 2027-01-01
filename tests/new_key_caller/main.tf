# Test helper, not part of the module: a caller that needs to know at plan whether it was given a
# policy, as libre-devops/iam-role/aws does. Used by tests/new_key.tftest.hcl.

terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  # Declared here so that the test's mocked provider is the one used. Without it Terraform starts
  # the real provider, which looks for credentials.
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

module "kms" {
  source = "../../"

  kms_keys = {
    "kms-ldo-euw2-tst-001" = {}
  }
}

locals {
  policies = {
    decrypt = module.kms.decrypt_policy_json_by_key["kms-ldo-euw2-tst-001"]
    use     = module.kms.use_policy_json_by_key["kms-ldo-euw2-tst-001"]
  }
}

resource "terraform_data" "attached" {
  for_each = { for name, json in local.policies : name => json if json != null }

  input = each.value
}

output "attached" {
  value = { for name, policy in terraform_data.attached : name => policy.output }
}
