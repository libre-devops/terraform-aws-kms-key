policytest {
  targets = ["kms_key.policy.hcl"]
}

# What the module builds when only the required inputs are given.
resource "aws_kms_key" "module_defaults" {
  attrs = {
    customer_master_key_spec           = "SYMMETRIC_DEFAULT"
    key_usage                          = "ENCRYPT_DECRYPT"
    custom_key_store_id                = null
    xks_key_id                         = null
    enable_key_rotation                = true
    deletion_window_in_days            = 30
    bypass_policy_lockout_safety_check = false
  }
}

# A hand-written key that leaves the kind of key and the deletion window to AWS.
resource "aws_kms_key" "kind_and_window_left_out" {
  attrs = {
    customer_master_key_spec           = null
    key_usage                          = null
    custom_key_store_id                = null
    xks_key_id                         = null
    enable_key_rotation                = true
    deletion_window_in_days            = null
    bypass_policy_lockout_safety_check = null
  }
}

resource "aws_kms_key" "rotation_off" {
  expect_failure = true
  attrs = {
    customer_master_key_spec           = "SYMMETRIC_DEFAULT"
    key_usage                          = "ENCRYPT_DECRYPT"
    custom_key_store_id                = null
    xks_key_id                         = null
    enable_key_rotation                = false
    deletion_window_in_days            = 30
    bypass_policy_lockout_safety_check = false
  }
}

# AWS leaves rotation off when nobody asks for it.
resource "aws_kms_key" "rotation_left_out" {
  expect_failure = true
  attrs = {
    customer_master_key_spec           = null
    key_usage                          = null
    custom_key_store_id                = null
    xks_key_id                         = null
    enable_key_rotation                = null
    deletion_window_in_days            = 30
    bypass_policy_lockout_safety_check = false
  }
}

# A signing key cannot rotate, so it is not asked to.
resource "aws_kms_key" "signing_key" {
  attrs = {
    customer_master_key_spec           = "ECC_NIST_P256"
    key_usage                          = "SIGN_VERIFY"
    custom_key_store_id                = null
    xks_key_id                         = null
    enable_key_rotation                = false
    deletion_window_in_days            = 30
    bypass_policy_lockout_safety_check = false
  }
}

# Nor can an HMAC key.
resource "aws_kms_key" "hmac_key" {
  attrs = {
    customer_master_key_spec           = "HMAC_256"
    key_usage                          = "GENERATE_VERIFY_MAC"
    custom_key_store_id                = null
    xks_key_id                         = null
    enable_key_rotation                = null
    deletion_window_in_days            = 30
    bypass_policy_lockout_safety_check = false
  }
}

# Nor a key in a custom key store.
resource "aws_kms_key" "custom_key_store" {
  attrs = {
    customer_master_key_spec           = "SYMMETRIC_DEFAULT"
    key_usage                          = "ENCRYPT_DECRYPT"
    custom_key_store_id                = "cks-00000000000000000"
    xks_key_id                         = null
    enable_key_rotation                = false
    deletion_window_in_days            = 30
    bypass_policy_lockout_safety_check = false
  }
}

# Nor a key whose material is in an external key store.
resource "aws_kms_key" "external_key_store" {
  attrs = {
    customer_master_key_spec           = "SYMMETRIC_DEFAULT"
    key_usage                          = "ENCRYPT_DECRYPT"
    custom_key_store_id                = "cks-00000000000000000"
    xks_key_id                         = "example-external-key"
    enable_key_rotation                = false
    deletion_window_in_days            = 30
    bypass_policy_lockout_safety_check = false
  }
}

resource "aws_kms_key" "short_deletion_window" {
  expect_failure = true
  attrs = {
    customer_master_key_spec           = "SYMMETRIC_DEFAULT"
    key_usage                          = "ENCRYPT_DECRYPT"
    custom_key_store_id                = null
    xks_key_id                         = null
    enable_key_rotation                = true
    deletion_window_in_days            = 7
    bypass_policy_lockout_safety_check = false
  }
}

resource "aws_kms_key" "lockout_check_bypassed" {
  expect_failure = true
  attrs = {
    customer_master_key_spec           = "SYMMETRIC_DEFAULT"
    key_usage                          = "ENCRYPT_DECRYPT"
    custom_key_store_id                = null
    xks_key_id                         = null
    enable_key_rotation                = true
    deletion_window_in_days            = 30
    bypass_policy_lockout_safety_check = true
  }
}
