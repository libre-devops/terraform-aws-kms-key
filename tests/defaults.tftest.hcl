# Plan-time tests for the module. The aws provider is mocked, so no credentials and no cloud calls
# are needed:
#   terraform init -backend=false && terraform test

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "000000000000"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }
}

variables {
  kms_keys = {
    "kms-ldo-euw2-tst-001" = {}
  }
  tags = { Environment = "Tst", Owner = "platform@example.com" }
}

run "secure_defaults" {
  command = plan

  assert {
    condition     = aws_kms_key.this["kms-ldo-euw2-tst-001"].enable_key_rotation == true
    error_message = "A symmetric encryption key should rotate by default."
  }

  assert {
    condition     = aws_kms_key.this["kms-ldo-euw2-tst-001"].deletion_window_in_days == 30
    error_message = "The deletion window should default to the longest, 30 days."
  }

  assert {
    condition     = aws_kms_key.this["kms-ldo-euw2-tst-001"].bypass_policy_lockout_safety_check == false
    error_message = "The policy lockout safety check should stay on by default."
  }

  assert {
    condition     = aws_kms_key.this["kms-ldo-euw2-tst-001"].key_usage == "ENCRYPT_DECRYPT" && aws_kms_key.this["kms-ldo-euw2-tst-001"].customer_master_key_spec == "SYMMETRIC_DEFAULT"
    error_message = "The default key should be a symmetric encryption key."
  }

  assert {
    condition     = aws_kms_key.this["kms-ldo-euw2-tst-001"].is_enabled == true && aws_kms_key.this["kms-ldo-euw2-tst-001"].multi_region == false
    error_message = "The default key should be enabled and single-Region."
  }

  assert {
    condition     = aws_kms_key.this["kms-ldo-euw2-tst-001"].tags == tomap({ Environment = "Tst", Owner = "platform@example.com" })
    error_message = "The key should carry the module's tags."
  }
}

run "names_the_key_with_an_alias" {
  command = plan

  assert {
    condition     = aws_kms_alias.this["kms-ldo-euw2-tst-001|kms-ldo-euw2-tst-001"].name == "alias/kms-ldo-euw2-tst-001"
    error_message = "The map key should become the alias alias/<name>."
  }

  assert {
    condition     = length(aws_kms_alias.this) == 1
    error_message = "A key with no extra aliases should have exactly one."
  }

  assert {
    condition     = output.alias_names["kms-ldo-euw2-tst-001"] == "alias/kms-ldo-euw2-tst-001"
    error_message = "The alias_names output should give the key's own alias."
  }
}

run "leaves_the_policy_to_aws_and_asks_nothing" {
  command = plan

  assert {
    condition     = length(data.aws_caller_identity.current) == 0
    error_message = "The caller identity should not be read when no policy is built."
  }

  assert {
    condition     = length(local.built_policies) == 0
    error_message = "No policy should be built for a key without policy_statements."
  }
}

run "adds_statements_to_the_account_statement" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = {
        policy_statements = [
          {
            sid     = "AllowCloudWatchLogs"
            actions = ["kms:Encrypt*", "kms:Decrypt*", "kms:GenerateDataKey*"]
            principals = [
              { type = "Service", identifiers = ["logs.eu-west-2.amazonaws.com"] },
              { type = "AWS", identifiers = ["arn:aws:iam::111111111111:role/example"] },
              { type = "AWS", identifiers = ["arn:aws:iam::222222222222:root"] }
            ]
            conditions = [
              { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-2:000000000000:log-group:*"] },
              { test = "StringEquals", variable = "aws:SourceAccount", values = ["000000000000"] }
            ]
          },
          {
            effect     = "Deny"
            actions    = ["kms:ScheduleKeyDeletion"]
            principals = [{ type = "AWS", identifiers = ["*"] }]
          }
        ]
      }
    }
  }

  assert {
    condition = jsondecode(aws_kms_key.this["kms-ldo-euw2-tst-001"].policy).Statement[0] == {
      Sid       = "EnableIamPolicies"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::000000000000:root" }
      Action    = "kms:*"
      Resource  = "*"
    }
    error_message = "The first statement should be the one AWS writes: the account decides, through IAM."
  }

  assert {
    condition = jsondecode(aws_kms_key.this["kms-ldo-euw2-tst-001"].policy).Statement[1] == {
      Sid    = "AllowCloudWatchLogs"
      Effect = "Allow"
      Principal = {
        Service = ["logs.eu-west-2.amazonaws.com"]
        AWS     = ["arn:aws:iam::111111111111:role/example", "arn:aws:iam::222222222222:root"]
      }
      Action   = ["kms:Encrypt*", "kms:Decrypt*", "kms:GenerateDataKey*"]
      Resource = ["*"]
      Condition = {
        ArnLike      = { "kms:EncryptionContext:aws:logs:arn" = ["arn:aws:logs:eu-west-2:000000000000:log-group:*"] }
        StringEquals = { "aws:SourceAccount" = ["000000000000"] }
      }
    }
    error_message = "A statement should keep its sid, group its principals by type and its conditions by test."
  }

  assert {
    condition = jsondecode(aws_kms_key.this["kms-ldo-euw2-tst-001"].policy).Statement[2] == {
      Effect    = "Deny"
      Principal = { AWS = ["*"] }
      Action    = ["kms:ScheduleKeyDeletion"]
      Resource  = ["*"]
    }
    error_message = "A statement without sid or conditions should leave both out."
  }

  assert {
    condition     = jsondecode(aws_kms_key.this["kms-ldo-euw2-tst-001"].policy).Version == "2012-10-17"
    error_message = "The policy should use the 2012-10-17 policy language."
  }
}

run "takes_a_whole_policy_as_it_is" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = {
        policy = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
      }
    }
  }

  assert {
    condition     = aws_kms_key.this["kms-ldo-euw2-tst-001"].policy == "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    error_message = "policy should reach the key unchanged."
  }

  assert {
    condition     = length(data.aws_caller_identity.current) == 0
    error_message = "The caller identity should not be read for a policy the caller wrote."
  }
}

run "refuses_both_policy_inputs" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = {
        policy = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
        policy_statements = [{
          actions    = ["kms:Decrypt"]
          principals = [{ type = "Service", identifiers = ["sns.amazonaws.com"] }]
        }]
      }
    }
  }

  expect_failures = [var.kms_keys]
}

run "refuses_a_policy_that_is_not_json" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = { policy = "not json" }
    }
  }

  expect_failures = [var.kms_keys]
}

run "refuses_a_statement_without_a_principal" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = {
        policy_statements = [{ actions = ["kms:Decrypt"], principals = [] }]
      }
    }
  }

  expect_failures = [var.kms_keys]
}

run "sets_the_rotation_period" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = { rotation_period_in_days = 180 }
    }
  }

  assert {
    condition     = aws_kms_key.this["kms-ldo-euw2-tst-001"].rotation_period_in_days == 180
    error_message = "rotation_period_in_days should reach the key."
  }
}

run "refuses_a_rotation_period_out_of_range" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = { rotation_period_in_days = 30 }
    }
  }

  expect_failures = [var.kms_keys]
}

run "warns_when_rotation_is_turned_off" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = { enable_key_rotation = false, rotation_period_in_days = 180 }
    }
  }

  expect_failures = [check.rotation_on]
}

run "does_not_rotate_a_signing_key" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = {
        key_usage                = "SIGN_VERIFY"
        customer_master_key_spec = "ECC_NIST_P256"
      }
    }
  }

  assert {
    condition     = aws_kms_key.this["kms-ldo-euw2-tst-001"].enable_key_rotation == false
    error_message = "An asymmetric key cannot rotate, so rotation should be off without a warning."
  }

  assert {
    condition     = output.rotation_enabled["kms-ldo-euw2-tst-001"] == false
    error_message = "The rotation_enabled output should say the key does not rotate."
  }
}

run "does_not_rotate_an_hmac_key" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = {
        key_usage                = "GENERATE_VERIFY_MAC"
        customer_master_key_spec = "HMAC_256"
      }
    }
  }

  assert {
    condition     = aws_kms_key.this["kms-ldo-euw2-tst-001"].enable_key_rotation == false
    error_message = "An HMAC key cannot rotate, so rotation should be off."
  }
}

run "refuses_rotation_on_a_key_that_cannot_rotate" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = {
        key_usage                = "SIGN_VERIFY"
        customer_master_key_spec = "RSA_2048"
        enable_key_rotation      = true
      }
    }
  }

  expect_failures = [var.kms_keys]
}

run "refuses_a_key_usage_aws_does_not_have" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = { key_usage = "ENCRYPT" }
    }
  }

  expect_failures = [var.kms_keys]
}

run "warns_about_a_short_deletion_window" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = { deletion_window_in_days = 7 }
    }
  }

  expect_failures = [check.deletion_window_30_days]
}

run "refuses_a_deletion_window_out_of_range" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = { deletion_window_in_days = 6 }
    }
  }

  expect_failures = [var.kms_keys]
}

run "adds_more_aliases" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = { aliases = ["app/payments", "kms-ldo-euw2-tst-001"] }
      "kms-ldo-euw2-tst-002" = {}
    }
  }

  assert {
    condition     = length(aws_kms_alias.this) == 3
    error_message = "Each key should have its own alias plus its extra ones, and a repeat of its own name should count once."
  }

  assert {
    condition     = aws_kms_alias.this["kms-ldo-euw2-tst-001|app/payments"].name == "alias/app/payments"
    error_message = "An extra alias should get the alias/ prefix."
  }

  assert {
    condition     = output.aliases["kms-ldo-euw2-tst-001|app/payments"].key_name == "kms-ldo-euw2-tst-001"
    error_message = "The aliases output should say which key an alias points at."
  }
}

run "refuses_one_alias_for_two_keys" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = { aliases = ["shared"] }
      "kms-ldo-euw2-tst-002" = { aliases = ["shared"] }
    }
  }

  expect_failures = [var.kms_keys]
}

run "refuses_a_name_aws_keeps" {
  command = plan

  variables {
    kms_keys = {
      "aws/s3" = {}
    }
  }

  expect_failures = [var.kms_keys]
}

run "refuses_a_name_with_the_alias_prefix" {
  command = plan

  variables {
    kms_keys = {
      "alias/kms-ldo-euw2-tst-001" = {}
    }
  }

  expect_failures = [var.kms_keys]
}

run "refuses_a_name_with_a_space" {
  command = plan

  variables {
    kms_keys = {
      "kms ldo" = {}
    }
  }

  expect_failures = [var.kms_keys]
}

run "puts_the_keys_in_the_region_given" {
  command = plan

  variables {
    region = "eu-west-1"
    kms_keys = {
      "kms-ldo-euw1-tst-001" = { tags = { Data = "Logs" } }
    }
  }

  assert {
    condition     = aws_kms_key.this["kms-ldo-euw1-tst-001"].region == "eu-west-1" && aws_kms_alias.this["kms-ldo-euw1-tst-001|kms-ldo-euw1-tst-001"].region == "eu-west-1"
    error_message = "region should reach the key and its alias."
  }

  assert {
    condition     = aws_kms_key.this["kms-ldo-euw1-tst-001"].tags == tomap({ Environment = "Tst", Owner = "platform@example.com", Data = "Logs" })
    error_message = "A key's own tags should be added to the module's tags."
  }
}

run "warns_when_there_is_nothing_to_build" {
  command = plan

  variables {
    kms_keys = {}
  }

  expect_failures = [check.has_kms_keys]

  assert {
    condition     = length(output.use_policy_json_by_key) == 0 && length(output.decrypt_policy_json_by_key) == 0
    error_message = "With no keys there is no policy to write."
  }
}

# IAM writes "everyone" as the string "*". A map with a key of * is refused by AWS.
run "writes_everyone_as_a_star" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = {
        policy_statements = [{
          sid        = "AllowUseThroughS3InThisAccount"
          actions    = ["kms:Decrypt", "kms:GenerateDataKey*"]
          principals = [{ type = "*", identifiers = ["*"] }]
          conditions = [
            { test = "StringEquals", variable = "kms:CallerAccount", values = ["000000000000"] },
            { test = "StringEquals", variable = "kms:ViaService", values = ["s3.eu-west-2.amazonaws.com"] },
          ]
        }]
      }
    }
  }

  assert {
    condition     = jsondecode(aws_kms_key.this["kms-ldo-euw2-tst-001"].policy).Statement[1].Principal == "*"
    error_message = "A principal of type * should be written as the string \"*\"."
  }

  assert {
    condition     = jsondecode(aws_kms_key.this["kms-ldo-euw2-tst-001"].policy).Statement[1].Condition.StringEquals["kms:CallerAccount"] == ["000000000000"]
    error_message = "The conditions that narrow everyone should still be written."
  }
}

run "refuses_a_principal_type_iam_does_not_have" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = {
        policy_statements = [{ actions = ["kms:Decrypt"], principals = [{ type = "Role", identifiers = ["arn:aws:iam::111111111111:role/example"] }] }]
      }
    }
  }

  expect_failures = [var.kms_keys]
}

run "refuses_everyone_mixed_with_other_principals" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = {
        policy_statements = [{
          actions = ["kms:Decrypt"]
          principals = [
            { type = "*", identifiers = ["*"] },
            { type = "AWS", identifiers = ["arn:aws:iam::111111111111:root"] },
          ]
        }]
      }
    }
  }

  expect_failures = [var.kms_keys]
}
