# check blocks run after every plan and apply and emit a warning (without blocking) when an
# invariant is violated. They are the place to enforce module-wide consistency.

# The module does nothing without at least one key.
check "has_kms_keys" {
  assert {
    condition     = length(var.kms_keys) > 0
    error_message = "No kms_keys were supplied, so this module creates nothing."
  }
}

# Rotation is the secure baseline for a key that can rotate; warn when one has it turned off.
check "rotation_on" {
  assert {
    condition     = alltrue([for name in keys(var.kms_keys) : local.can_rotate[name] ? local.rotates[name] : true])
    error_message = "A key that can rotate has enable_key_rotation = false, so the same key material encrypts for as long as the key lives."
  }
}

# A key that is gone takes everything it encrypted with it, so the longest wait is the baseline.
check "deletion_window_30_days" {
  assert {
    condition     = alltrue([for key in values(var.kms_keys) : key.deletion_window_in_days == 30])
    error_message = "A key has deletion_window_in_days under 30, which shortens the time to notice a deletion and cancel it. Fine for a test key."
  }
}
