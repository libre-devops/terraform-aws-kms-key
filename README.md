<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform AWS KMS Key

KMS keys keyed by name, with rotation on, the longest deletion window and a key policy you only add to.

[![CI](https://github.com/libre-devops/terraform-aws-kms-key/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-aws-kms-key/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-aws-kms-key?sort=semver&label=release)](https://github.com/libre-devops/terraform-aws-kms-key/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-aws-kms-key)](./LICENSE)

---

## Overview

A KMS key has no name of its own, so the key of the `kms_keys` map becomes its alias
(`alias/<name>`), and `aliases` adds more. Each key is built with these defaults:

| Setting | Default | Why |
|---------|---------|-----|
| `enable_key_rotation` | on, for a key that can rotate | AWS leaves it off. Only a symmetric encryption key that AWS KMS holds can rotate: a signing key, an HMAC key or a key in a custom key store is left alone. |
| `rotation_period_in_days` | unset, which is once a year | Takes 90 to 2560 days. |
| `deletion_window_in_days` | 30 | The longest wait AWS allows before a deleted key is gone, and with it everything it encrypted. |
| `bypass_policy_lockout_safety_check` | false | AWS refuses a key policy that would stop its author from changing the policy again. |

Who can use a key is settled in one of three ways (one for each key):

| Input | Key policy |
|-------|------------|
| neither | the one AWS writes itself: the account decides, through IAM policies |
| `policy_statements` | that statement plus yours, for what IAM cannot grant on its own: an AWS service or another account |
| `policy` | your JSON, whole |

The outputs are maps by key name. `arns` is what other modules take as a KMS key; `alias_names`,
`key_ids`, `rotation_enabled`, `regions` and `tags` describe the keys, and `aliases` lists every
alias with the key it points at. `use_policy_json_by_key` and `decrypt_policy_json_by_key` are the IAM
policies of [who can use a key](#who-can-use-a-key).

### Who can use a key

Each key that encrypts has two IAM policies among the outputs. Give one to a role in the key's account
as an inline policy, as in [Usage](#usage).

| Output | Allows, on that key only |
|--------|--------------------------|
| `use_policy_json_by_key` | `kms:Encrypt` and `kms:Decrypt`, and `kms:GenerateDataKey` on a symmetric key |
| `decrypt_policy_json_by_key` | `kms:Decrypt` |

- A policy is worth what the key's own policy leaves to IAM. The default policy and `policy_statements`
  leave all of it, through the statement for the account.
  [Without that statement](https://docs.aws.amazon.com/kms/latest/developerguide/key-policy-default.html#key-policy-default-allow-root-enable-iam)
  an IAM policy that allows access does nothing, so with a `policy` of your own keep the statement, or
  name the role in the key policy.
- The [AWS Encryption SDK](https://docs.aws.amazon.com/encryption-sdk/latest/developer-guide/use-kms-keyring.html#kms-keyring-permissions)
  encrypts with a data key, which takes `kms:GenerateDataKey`. Only a
  [symmetric key](https://docs.aws.amazon.com/kms/latest/APIReference/API_GenerateDataKey.html) makes one.
- Neither policy manages the key, describes it, re-encrypts with it or
  [creates grants](https://docs.aws.amazon.com/kms/latest/developerguide/key-policy-default.html#key-policy-service-integration),
  which some AWS services need from whoever attaches an encrypted resource.
- A key that signs, makes HMACs or agrees on keys has neither policy, because it
  [does not encrypt](https://docs.aws.amazon.com/kms/latest/developerguide/key-policy-default.html#key-policy-users-crypto).
- The policies name the key by its ARN, [as IAM asks](https://docs.aws.amazon.com/kms/latest/developerguide/cmks-in-iam-policies.html),
  so they are known after the first apply. They do not cover a replica in another Region, which
  [has an ARN of its own](https://docs.aws.amazon.com/kms/latest/developerguide/multi-region-keys-auth.html).
- To read a bucket or a secret, take the read policy of
  [terraform-aws-s3-bucket](https://github.com/libre-devops/terraform-aws-s3-bucket) or
  [terraform-aws-secrets-manager-secret](https://github.com/libre-devops/terraform-aws-secrets-manager-secret).
  It covers the key too, and only through that service.

### Cost

A key costs $1 a month, charged by the hour, whatever its kind. The first and the second rotation
of a key each add $1 a month and later ones add nothing, so a key that rotates once a year costs $3
a month from its third year. See [AWS KMS pricing](https://aws.amazon.com/kms/pricing/) for requests.

### Deleting a key

`terraform destroy` removes the aliases at once and schedules the key for deletion. For
`deletion_window_in_days` the key stays in the account as pending deletion: it cannot be used and it
is not charged. To bring it back in that time:

```bash
aws kms cancel-key-deletion --key-id <key id>
aws kms enable-key --key-id <key id>
```

## Azure equivalent

| Azure | AWS | Notes |
|-------|-----|-------|
| Azure Key Vault (keys) | AWS KMS | A Key Vault key lives in a vault, which holds the access model, the network rules and the soft delete settings. A KMS key stands on its own in a region, with its own key policy and its own wait before deletion: 7 to 30 days, where Key Vault keeps a deleted key for 7 to 90. |
| Azure Key Vault Managed HSM | AWS CloudHSM (as an AWS KMS custom key store) | `custom_key_store_id` puts a key in a store that exists. This module does not create the store. |
| Key Vault Crypto User role assignment | An IAM policy on the user's role | `use_policy_json_by_key` and `decrypt_policy_json_by_key`. |
| Azure Key Vault (secrets) | AWS Secrets Manager | Not in this module. |
| Azure Key Vault (certificates) | AWS Certificate Manager | Not in this module. |

Libre DevOps Azure module: [terraform-azurerm-keyvault](https://github.com/libre-devops/terraform-azurerm-keyvault).

## Usage

```hcl
module "kms" {
  source  = "libre-devops/kms-key/aws"
  version = "~> 6.0"

  tags = module.rg.tags[local.rg_name]

  kms_keys = {
    (local.key_name) = {}
  }
}

# The key's ARN is what the next module takes.
module "next" {
  source = "libre-devops/<module>/aws"

  kms_key_arn = module.kms.arns[local.key_name]
  tags        = module.rg.tags[local.rg_name]
}
```

A role that decrypts with the key, here with
[terraform-aws-iam-role](https://github.com/libre-devops/terraform-aws-iam-role):

```hcl
      inline_policies = {
        decrypt = { json = module.kms.decrypt_policy_json_by_key[local.key_name] }
      }
```

A key that an AWS service uses needs a statement for that service, since IAM cannot grant one:

```hcl
  kms_keys = {
    (local.key_name) = {
      policy_statements = [{
        sid        = "AllowSns"
        actions    = ["kms:Decrypt", "kms:GenerateDataKey*"]
        principals = [{ type = "Service", identifiers = ["sns.amazonaws.com"] }]
      }]
    }
  }
```

## Examples

- [`examples/minimal`](./examples/minimal) - one key, required inputs only.
- [`examples/complete`](./examples/complete) - an encryption key with a role that decrypts with it, a
  key CloudWatch Logs uses and a signing key, in a resource group.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `rotation_on` | `aws_kms_key` | Set `enable_key_rotation` to true on a key that can rotate, so that new data is encrypted with new key material every year. |
| `deletion_window_30_days` | `aws_kms_key` | Set `deletion_window_in_days` to 30, so that there is as long as AWS allows to notice a deleted key and cancel the deletion. |
| `policy_lockout_check_on` | `aws_kms_key` | Set `bypass_policy_lockout_safety_check` to false, so that AWS refuses a key policy that would lock its author out. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-aws` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform policies and
their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy
recipes mirror the action; `just e2e` applies an example then always destroys it, defaulting to
`minimal`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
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

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_kms_alias.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_alias) | resource |
| [aws_kms_key.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key) | resource |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_kms_keys"></a> [kms\_keys](#input\_kms\_keys) | KMS keys to create, keyed by name. A key has no name of its own in AWS, so the map key becomes<br/>    its alias: alias/<name>. aliases adds more.<br/><br/>    Secure defaults: rotation on for the keys that can rotate (symmetric encryption keys that AWS<br/>    KMS holds; AWS leaves it off), once a year unless rotation\_period\_in\_days says otherwise (90 to<br/>    2560), the longest deletion window (deletion\_window\_in\_days = 30, the 7 to 30 day wait before a<br/>    deleted key is gone for good), and bypass\_policy\_lockout\_safety\_check = false, so a policy that<br/>    would lock the caller out of the key is refused.<br/><br/>    key\_usage takes ENCRYPT\_DECRYPT (the default), SIGN\_VERIFY, GENERATE\_VERIFY\_MAC or<br/>    KEY\_AGREEMENT, and customer\_master\_key\_spec the matching key spec (SYMMETRIC\_DEFAULT is the<br/>    default). Neither can change after the key is made. enable\_key\_rotation = true on a key that<br/>    cannot rotate is refused at plan.<br/><br/>    POLICY: with neither policy input set, the key gets the policy AWS writes itself: the account<br/>    decides who uses the key, through IAM policies. policy\_statements keeps that statement and adds<br/>    yours, for what IAM cannot grant on its own: an AWS service (CloudWatch Logs, SNS) or another<br/>account. Each statement takes actions and principals, with optional sid, effect (Allow),<br/>    resources (["*"], which in a key policy means this key) and conditions. A principal has a type<br/>    (AWS, Service, Federated or CanonicalUser) and identifiers; type * with identifiers ["*"] is<br/>    everyone, to be narrowed with conditions. policy replaces the<br/>    whole policy with your JSON; leave the account statement in it, or only the principals it names<br/>    can ever manage the key.<br/><br/>    multi\_region makes a multi-Region primary key. custom\_key\_store\_id and xks\_key\_id place the key<br/>    in a custom key store. tags are added to the module's tags. timeouts sets the create timeout;<br/>    unset uses the provider's default. | <pre>map(object({<br/>    description              = optional(string)<br/>    key_usage                = optional(string, "ENCRYPT_DECRYPT")<br/>    customer_master_key_spec = optional(string, "SYMMETRIC_DEFAULT")<br/>    multi_region             = optional(bool, false)<br/>    is_enabled               = optional(bool, true)<br/><br/>    enable_key_rotation     = optional(bool)<br/>    rotation_period_in_days = optional(number)<br/>    deletion_window_in_days = optional(number, 30)<br/><br/>    policy = optional(string)<br/>    policy_statements = optional(list(object({<br/>      sid       = optional(string)<br/>      effect    = optional(string, "Allow")<br/>      actions   = list(string)<br/>      resources = optional(list(string), ["*"])<br/>      principals = list(object({<br/>        type        = string<br/>        identifiers = list(string)<br/>      }))<br/>      conditions = optional(list(object({<br/>        test     = string<br/>        variable = string<br/>        values   = list(string)<br/>      })), [])<br/>    })), [])<br/>    bypass_policy_lockout_safety_check = optional(bool, false)<br/><br/>    custom_key_store_id = optional(string)<br/>    xks_key_id          = optional(string)<br/><br/>    aliases = optional(list(string), [])<br/>    tags    = optional(map(string), {})<br/><br/>    timeouts = optional(object({<br/>      create = optional(string)<br/>    }), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_region"></a> [region](#input\_region) | Region to create the keys in. Unset means the provider's region. | `string` | `null` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to apply to the keys. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_alias_arns"></a> [alias\_arns](#output\_alias\_arns) | Map of key name to the ARN of its own alias (alias/<name>). |
| <a name="output_alias_names"></a> [alias\_names](#output\_alias\_names) | Map of key name to its own alias name (alias/<name>), which other resources accept in place of the key id. |
| <a name="output_aliases"></a> [aliases](#output\_aliases) | Every alias, keyed "<key name>\|<alias>", with its name, ARN and the key it points at. |
| <a name="output_arns"></a> [arns](#output\_arns) | Map of key name to the key's ARN. This is what other modules take as a KMS key. |
| <a name="output_decrypt_policy_json_by_key"></a> [decrypt\_policy\_json\_by\_key](#output\_decrypt\_policy\_json\_by\_key) | Map of key name to an IAM policy, as JSON, that lets its holder decrypt with that key only. It does not encrypt. It is worth what the key's policy leaves to IAM: all of it with the default policy and with policy\_statements, and with a policy of your own only what that policy gives the account. Only for keys with key\_usage ENCRYPT\_DECRYPT. Known after the first apply. |
| <a name="output_key_ids"></a> [key\_ids](#output\_key\_ids) | Map of key name to the key id. |
| <a name="output_kms_keys"></a> [kms\_keys](#output\_kms\_keys) | The full aws\_kms\_key resources, keyed by name. |
| <a name="output_regions"></a> [regions](#output\_regions) | Map of key name to the region it is in. |
| <a name="output_rotation_enabled"></a> [rotation\_enabled](#output\_rotation\_enabled) | Map of key name to whether the key rotates. |
| <a name="output_tags"></a> [tags](#output\_tags) | Map of key name to its tags. |
| <a name="output_use_policy_json_by_key"></a> [use\_policy\_json\_by\_key](#output\_use\_policy\_json\_by\_key) | Map of key name to an IAM policy, as JSON, that lets its holder encrypt and decrypt with that key only, and make data keys with it when it is symmetric. It does not manage the key, re-encrypt or create grants. It is worth what the key's policy leaves to IAM: all of it with the default policy and with policy\_statements, and with a policy of your own only what that policy gives the account. Only for keys with key\_usage ENCRYPT\_DECRYPT. Known after the first apply. |
<!-- END_TF_DOCS -->
