# A caller that attaches a key's policies in the same apply as the key. The aws provider is mocked, so
# the apply makes nothing and calls nothing.

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_resource "aws_kms_key" {
    defaults = {
      arn = "arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab"
    }
  }
}

# An apply, because the key's ARN is not known at plan. It fails at its own plan if the caller, which
# asks whether it was given a policy, needs the ARN before that.
run "policies_attached_in_the_same_apply" {
  command = apply

  module {
    source = "./tests/new_key_caller"
  }

  assert {
    condition     = keys(output.attached) == ["decrypt", "use"]
    error_message = "Both policies should be attached."
  }

  assert {
    condition     = alltrue([for policy in values(output.attached) : jsondecode(policy).Statement[0].Resource == ["arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab"]])
    error_message = "The policies should name the key once its ARN is known."
  }
}
