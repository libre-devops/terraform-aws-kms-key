# Tests of the IAM policies for whoever uses a key. The aws provider is mocked, and each key has an ARN
# of its own that is known at plan, so that a test can follow it to the policies.

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }
}

override_resource {
  override_during = plan
  target          = aws_kms_key.this["kms-ldo-euw2-tst-001"]

  values = {
    arn = "arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab"
  }
}

override_resource {
  override_during = plan
  target          = aws_kms_key.this["kms-ldo-euw2-tst-002"]

  values = {
    arn = "arn:aws:kms:eu-west-2:111122223333:key/0987dcba-09fe-87dc-65ba-ab0987654321"
  }
}

run "symmetric_keys" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = {}
      "kms-ldo-euw2-tst-002" = {}
    }
  }

  assert {
    condition = output.use_policy_json_by_key["kms-ldo-euw2-tst-001"] == jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid      = "UseKey"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]
        Resource = ["arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab"]
      }]
    })
    error_message = "The use policy should encrypt, decrypt and make data keys with that key only."
  }

  assert {
    condition = output.decrypt_policy_json_by_key["kms-ldo-euw2-tst-002"] == jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid      = "DecryptWithKey"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = ["arn:aws:kms:eu-west-2:111122223333:key/0987dcba-09fe-87dc-65ba-ab0987654321"]
      }]
    })
    error_message = "The decrypt policy should decrypt with that key only, and not encrypt."
  }

  assert {
    condition     = keys(output.use_policy_json_by_key) == ["kms-ldo-euw2-tst-001", "kms-ldo-euw2-tst-002"] && keys(output.decrypt_policy_json_by_key) == ["kms-ldo-euw2-tst-001", "kms-ldo-euw2-tst-002"]
    error_message = "Each key that encrypts should have both policies."
  }
}

run "an_asymmetric_key_that_encrypts" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = { customer_master_key_spec = "RSA_4096" }
    }
  }

  assert {
    condition = output.use_policy_json_by_key["kms-ldo-euw2-tst-001"] == jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid      = "UseKey"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:Encrypt"]
        Resource = ["arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab"]
      }]
    })
    error_message = "An RSA key makes no data keys, so its use policy should only encrypt and decrypt."
  }

  assert {
    condition     = jsondecode(output.decrypt_policy_json_by_key["kms-ldo-euw2-tst-001"]).Statement[0].Action == ["kms:Decrypt"]
    error_message = "An RSA key that encrypts should have a decrypt policy."
  }
}

run "no_policy_for_a_key_that_does_not_encrypt" {
  command = plan

  variables {
    kms_keys = {
      "kms-ldo-euw2-tst-001" = { key_usage = "SIGN_VERIFY", customer_master_key_spec = "ECC_NIST_P256" }
      "kms-ldo-euw2-tst-002" = {}
    }
  }

  assert {
    condition     = keys(output.use_policy_json_by_key) == ["kms-ldo-euw2-tst-002"] && keys(output.decrypt_policy_json_by_key) == ["kms-ldo-euw2-tst-002"]
    error_message = "A signing key cannot encrypt, so it should have neither policy."
  }
}
