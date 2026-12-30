data "aws_caller_identity" "current" {}

locals {
  region = lookup(var.regions, var.loc, "eu-west-2")

  rg_name       = "rg-${var.short}-${var.loc}-${terraform.workspace}-kms-001"
  key_name      = "kms-${var.short}-${var.loc}-${terraform.workspace}-kms-001"
  logs_key_name = "kms-${var.short}-${var.loc}-${terraform.workspace}-kms-002"
  sign_key_name = "kms-${var.short}-${var.loc}-${terraform.workspace}-kms-003"
}

# Tags first, then the resource group whose tags put the keys in it.
module "tags" {
  source  = "libre-devops/tags/aws"
  version = "~> 6.0"

  environment = "prd"
  cost_centre = "1888/67"
  owner       = "platform@example.com"

  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo

  additional_tags = {
    Application = "terraform-aws-kms-key"
    ManagedBy   = "Terraform"
  }
}

module "rg" {
  source  = "libre-devops/resource-group/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  resource_groups = {
    (local.rg_name) = {
      description = "The keys of the terraform-aws-kms-key complete example."
    }
  }
}

# Complete call: a key for data, a key an AWS service uses, and a signing key.
module "kms" {
  source = "../../"

  region = local.region
  tags   = module.rg.tags[local.rg_name]

  kms_keys = {
    # A symmetric encryption key that rotates twice a year, with a second alias. The account
    # decides who uses it, through IAM.
    (local.key_name) = {
      description             = "Data at rest for ${var.short} in ${terraform.workspace}."
      rotation_period_in_days = 180
      aliases                 = ["${var.short}/${terraform.workspace}/data"]
      tags                    = { Data = "Application" }
      timeouts                = { create = "5m" }
    }

    # A key CloudWatch Logs encrypts log groups with. IAM cannot grant a service, so the key policy
    # does, for this account's log groups only.
    (local.logs_key_name) = {
      description = "CloudWatch Logs log groups for ${var.short} in ${terraform.workspace}."

      policy_statements = [{
        sid     = "AllowCloudWatchLogs"
        actions = ["kms:Encrypt*", "kms:Decrypt*", "kms:ReEncrypt*", "kms:GenerateDataKey*", "kms:Describe*"]

        principals = [{
          type        = "Service"
          identifiers = ["logs.${local.region}.amazonaws.com"]
        }]

        conditions = [{
          test     = "ArnLike"
          variable = "kms:EncryptionContext:aws:logs:arn"
          values   = ["arn:aws:logs:${local.region}:${data.aws_caller_identity.current.account_id}:log-group:*"]
        }]
      }]
    }

    # An asymmetric key that signs and verifies. A key like this cannot rotate, so the module
    # leaves rotation off without being told.
    (local.sign_key_name) = {
      description              = "Signing key for ${var.short} in ${terraform.workspace}."
      key_usage                = "SIGN_VERIFY"
      customer_master_key_spec = "ECC_NIST_P256"
    }
  }
}
