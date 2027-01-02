<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

Three keys in a resource group: an encryption key with its own rotation period and a second alias,
a key whose policy lets CloudWatch Logs use it, and a signing key. A role holds the module's decrypt
policy for the first key and nothing else, and whoever applies the example may assume it. The
environment comes from the Terraform workspace (`terraform.workspace`), not a variable. Run it with
`just e2e complete`, which applies the stack then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
data "aws_caller_identity" "current" {}

# The role or user Terraform is running as, without the session's name: who may assume the decrypter
# below.
data "aws_iam_session_context" "current" {
  arn = data.aws_caller_identity.current.arn
}

locals {
  region = lookup(var.regions, var.loc, "eu-west-2")

  rg_name        = "rg-${var.short}-${var.loc}-${terraform.workspace}-kms-001"
  key_name       = "kms-${var.short}-${var.loc}-${terraform.workspace}-kms-001"
  logs_key_name  = "kms-${var.short}-${var.loc}-${terraform.workspace}-kms-002"
  sign_key_name  = "kms-${var.short}-${var.loc}-${terraform.workspace}-kms-003"
  decrypter_role = "role-${var.short}-${terraform.workspace}-kms-decrypt"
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
          test     = "StringLike"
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

# A role that holds the decrypt policy of the first key and nothing else, which is all that a workload
# needs to read what was encrypted with it. Whoever runs this apply may assume it. The self-test does,
# to show that the policy is enough and lets through nothing else.
module "iam_role" {
  source  = "libre-devops/iam-role/aws"
  version = "~> 6.0"

  tags = module.rg.tags[local.rg_name]

  roles = {
    (local.decrypter_role) = {
      description     = "Decrypts with ${local.key_name}, and nothing else."
      trust           = { aws_principals = [data.aws_iam_session_context.current.issuer_arn] }
      inline_policies = { decrypt-data = { json = module.kms.decrypt_policy_json_by_key[local.key_name] } }
    }
  }
}
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.0.0, < 7.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.0.0, < 7.0.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_iam_role"></a> [iam\_role](#module\_iam\_role) | libre-devops/iam-role/aws | ~> 6.0 |
| <a name="module_kms"></a> [kms](#module\_kms) | ../../ | n/a |
| <a name="module_rg"></a> [rg](#module\_rg) | libre-devops/resource-group/aws | ~> 6.0 |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/aws | ~> 6.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |
| [aws_iam_session_context.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_session_context) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_deployed_branch"></a> [deployed\_branch](#input\_deployed\_branch) | Git branch the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_branch. | `string` | `""` | no |
| <a name="input_deployed_repo"></a> [deployed\_repo](#input\_deployed\_repo) | Repository URL the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_repo. | `string` | `""` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short AWS region code used in resource names (for example euw2). | `string` | `"euw2"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to AWS region names. | `map(string)` | <pre>{<br/>  "eun1": "eu-north-1",<br/>  "euw1": "eu-west-1",<br/>  "euw2": "eu-west-2",<br/>  "use1": "us-east-1"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_alias_names"></a> [alias\_names](#output\_alias\_names) | Map of key name to its alias. |
| <a name="output_aliases"></a> [aliases](#output\_aliases) | Every alias, with the key it points at. |
| <a name="output_arns"></a> [arns](#output\_arns) | Map of key name to ARN. |
| <a name="output_data_key_name"></a> [data\_key\_name](#output\_data\_key\_name) | Name of the key that the decrypter role decrypts with. |
| <a name="output_decrypt_policy_json_by_key"></a> [decrypt\_policy\_json\_by\_key](#output\_decrypt\_policy\_json\_by\_key) | Map of key name to the IAM policy of whoever decrypts with that key. |
| <a name="output_decrypter_role_name"></a> [decrypter\_role\_name](#output\_decrypter\_role\_name) | Name of the role that holds the decrypt policy of the first key and nothing else. |
| <a name="output_logs_key_name"></a> [logs\_key\_name](#output\_logs\_key\_name) | Name of the key that CloudWatch Logs uses, which the decrypter role cannot use. |
| <a name="output_rotation_enabled"></a> [rotation\_enabled](#output\_rotation\_enabled) | Map of key name to whether the key rotates. |
<!-- END_TF_DOCS -->
