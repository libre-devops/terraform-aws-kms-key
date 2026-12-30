# The secure defaults of this module's KMS keys. In an HCP Terraform or Terraform Enterprise policy set they check
# every aws_kms_key in a plan, whichever module or resource block it comes from.
policy {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0, < 7.0.0"
    }
  }
}

resource_policy "aws_kms_key" "rotation_on" {
  enforcement_level = "advisory"

  locals {
    # Only a symmetric encryption key that AWS KMS holds can rotate. AWS makes that kind when both are left out.
    symmetric   = attrs.customer_master_key_spec == null || attrs.customer_master_key_spec == "SYMMETRIC_DEFAULT"
    encrypts    = attrs.key_usage == null || attrs.key_usage == "ENCRYPT_DECRYPT"
    held_by_kms = attrs.custom_key_store_id == null
    not_in_xks  = attrs.xks_key_id == null
    can_rotate  = core::alltrue([local.symmetric, local.encrypts, local.held_by_kms, local.not_in_xks])
  }

  enforce {
    condition     = local.can_rotate ? attrs.enable_key_rotation == true : true
    error_message = "Set enable_key_rotation to true, so that new data is encrypted with new key material every year. AWS leaves rotation off when nobody asks for it."
  }
}

resource_policy "aws_kms_key" "deletion_window_30_days" {
  enforcement_level = "advisory"

  enforce {
    # AWS waits 30 days when the argument is left out.
    condition     = attrs.deletion_window_in_days == null || attrs.deletion_window_in_days == 30
    error_message = "Set deletion_window_in_days to 30, so that there is as long as AWS allows to notice a deleted key and cancel the deletion. Ignore this for a test key you mean to throw away."
  }
}

resource_policy "aws_kms_key" "policy_lockout_check_on" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.bypass_policy_lockout_safety_check != true
    error_message = "Set bypass_policy_lockout_safety_check to false, so that AWS refuses a key policy that would stop its own author from changing the policy again."
  }
}
