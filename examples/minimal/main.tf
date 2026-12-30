locals {
  region = lookup(var.regions, var.loc, "eu-west-2")
}

# Minimal call: one key, required inputs only. It is a symmetric encryption key that rotates once a
# year, with the alias alias/<its name>, and the account decides who uses it through IAM. The
# environment comes from the Terraform workspace (terraform.workspace), not a variable.
module "kms" {
  source = "../../"

  kms_keys = {
    "kms-${var.short}-${var.loc}-${terraform.workspace}-kms-min" = {}
  }
}
