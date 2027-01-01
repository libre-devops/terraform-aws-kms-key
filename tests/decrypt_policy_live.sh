#!/usr/bin/env bash
# Live proof that the module's decrypt policy is enough to decrypt with a key, and lets through nothing
# else. The self-test runs it once the complete example is applied, signed in as the identity that
# applied it. It needs terraform, aws and jq.
#
#   decrypt_policy_live.sh <the complete example's directory>
#
# The identity that applied the example encrypts a line with the first key and with the key that
# CloudWatch Logs uses. Then, as the role that holds decrypt_policy_json_by_key of the first key and
# nothing else:
#
#   1. it decrypts what was encrypted with the first key;
#   2. it is refused what was encrypted with the other key;
#   3. it is refused to encrypt, or to make a data key, with the first key.
#
# Exit: 0 when all of it holds, 1 when something does not. No account id, identity, credential or data
# key is printed.
set -euo pipefail

example="$(cd "${1:?Give the directory of the complete example.}" && pwd)"

for tool in aws jq terraform; do
  command -v "$tool" >/dev/null || {
    echo "$tool is not installed." >&2
    exit 1
  }
done
export AWS_PAGER=""

failed=0
proved() { printf 'PROVED: %s\n' "$*"; }
wrong() {
  printf 'WRONG:  %s\n' "$*" >&2
  failed=$((failed + 1))
}
finish() {
  if [[ "$failed" -gt 0 ]]; then
    echo "$failed of the checks did not hold." >&2
    exit 1
  fi
  echo "All of it holds."
}

# What AWS refuses, it refuses by the ARN of the role, which has the account id in it.
last_line() { sed -E 's/[0-9]{12}/<account id>/g' <<<"$1" | tail -n 1 | cut -c1-300; }

data_key="$(terraform -chdir="$example" output -raw data_key_name)"
logs_key="$(terraform -chdir="$example" output -raw logs_key_name)"
role="$(terraform -chdir="$example" output -raw decrypter_role_name)"
arns="$(terraform -chdir="$example" output -json arns)"
data_key_arn="$(jq -r --arg name "$data_key" '.[$name]' <<<"$arns")"
logs_key_arn="$(jq -r --arg name "$logs_key" '.[$name]' <<<"$arns")"
AWS_REGION="$(cut -d: -f4 <<<"$data_key_arn")"
export AWS_REGION

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# --- As the identity that applied the example --------------------------------------------------------

line="Encrypted for the decrypter role."
printf '%s' "$line" >"$work/plaintext"

# encrypt <key ARN> <file>: the line, encrypted with that key.
encrypt() {
  aws kms encrypt --key-id "$1" --plaintext "fileb://$work/plaintext" --query CiphertextBlob --output text | base64 --decode >"$2"
}
if ! encrypt "$data_key_arn" "$work/data" || ! encrypt "$logs_key_arn" "$work/logs"; then
  echo "Could not encrypt with the two keys, so there is nothing to decrypt." >&2
  exit 1
fi

# --- As the decrypter role ---------------------------------------------------------------------------

caller="$(aws sts get-caller-identity --output json)"
account="$(jq -r .Account <<<"$caller")"
partition="$(jq -r '.Arn | split(":")[1]' <<<"$caller")"

# A new role takes a moment to be known everywhere.
credentials=""
for _ in $(seq 12); do
  if credentials="$(aws sts assume-role --role-arn "arn:${partition}:iam::${account}:role/${role}" \
    --role-session-name decrypt-policy-proof --duration-seconds 900 --query Credentials --output json 2>/dev/null)"; then
    break
  fi
  credentials=""
  sleep 5
done
[[ -n "$credentials" ]] || {
  wrong "Could not assume the role $role."
  finish
}
read -r access_key secret_key session_token < <(jq -r '"\(.AccessKeyId) \(.SecretAccessKey) \(.SessionToken)"' <<<"$credentials")
if [[ -n "${GITHUB_ACTIONS:-}" ]]; then
  printf '::add-mask::%s\n' "$access_key" "$secret_key" "$session_token"
fi

as_decrypter() {
  env -u AWS_PROFILE AWS_ACCESS_KEY_ID="$access_key" AWS_SECRET_ACCESS_KEY="$secret_key" AWS_SESSION_TOKEN="$session_token" aws "$@"
}

# refused <what is proved> <aws arguments>: AWS refuses the role, and for want of a permission. What
# was let through is not printed, because it can be a data key.
refused() {
  local claim="$1" answer
  shift
  if answer="$(as_decrypter "$@" 2>&1)"; then
    wrong "$claim: it was allowed."
  elif [[ "$answer" == *AccessDenied* ]]; then
    proved "$claim."
  else
    wrong "$claim: it failed for another reason: $(last_line "$answer")"
  fi
}

# The role's policy takes a moment to be known everywhere too, so the first decrypt has two minutes.
answer=""
for _ in $(seq 24); do
  if answer="$(as_decrypter kms decrypt --key-id "$data_key_arn" --ciphertext-blob "fileb://$work/data" --query Plaintext --output text 2>&1)"; then
    break
  fi
  sleep 5
done
if [[ "$answer" == "$(base64 --wrap=0 <"$work/plaintext")" ]]; then
  proved "$data_key: the decrypter got back the line that was encrypted with this key."
else
  wrong "$data_key: the decrypter did not get back the line: $(last_line "$answer")"
fi

refused "$logs_key: the decrypter is refused what was encrypted with this other key" kms decrypt --key-id "$logs_key_arn" --ciphertext-blob "fileb://$work/logs"
refused "$data_key: the decrypter is refused to encrypt" kms encrypt --key-id "$data_key_arn" --plaintext "fileb://$work/plaintext"
refused "$data_key: the decrypter is refused a data key" kms generate-data-key --key-id "$data_key_arn" --key-spec AES_256

finish
