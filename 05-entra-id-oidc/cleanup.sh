#!/usr/bin/env bash
# Removes Lab 05 gateway resources and, when its creation id is on disk, the
# Lab 05 Trusted IdP. Does not delete the Identity directory, JIT principals,
# Lab 04 principals, other Trusted IdPs, the AI Gateway, the Data Plane, or
# $LABS_DIR/.env. Adoption is not reversed.
#
#   bash cleanup.sh --dry-run    show the delete plan and stop
#   bash cleanup.sh              delete
set -euo pipefail

dry_run=0
if [[ "${1:-}" == "--dry-run" ]]; then
  dry_run=1
elif [[ -n "${1:-}" ]]; then
  echo "Usage: $0 [--dry-run]" >&2
  exit 1
fi

cd "$LABS_DIR/05-entra-id-oidc"
export PATH="$HOME/.local/bin:$PATH"

set -a
source "$LABS_DIR/.env"
set +a

if [[ -z "${STS_LAB05_ENTRA_TENANT_ID:-}" || -z "${STS_LAB05_KONG_CLIENT_ID:-}" ]]; then
  echo "Set STS_LAB05_ENTRA_TENANT_ID and STS_LAB05_KONG_CLIENT_ID in \$LABS_DIR/.env" >&2
  exit 1
fi

export STS_LAB05_ENTRA_ISSUER="https://login.microsoftonline.com/${STS_LAB05_ENTRA_TENANT_ID}/v2.0"

for yaml in \
  config/07-model-jit.yaml \
  config/04-model.yaml \
  config/06-auth-strategy-jit.yaml \
  config/03-auth-strategy.yaml \
  config/02-provider.yaml
do
  if [[ ! -f "$yaml" ]]; then
    echo "Missing $yaml. Cleanup only plans the Lab 05 files in config/." >&2
    exit 1
  fi
done

# Refs already accepted for deletion in this run. A dry-run does not apply
# those deletes, so Kong can refuse the next plan while one of them still
# exists. That refusal is expected only when the blocker is one of these refs.
planned_delete_refs=" "
deferred_plans=0

remember_ref() {
  local ref="$1"
  if [[ "$planned_delete_refs" == *" $ref "* ]]; then
    return 0
  fi
  planned_delete_refs+="$ref "
}

# Kong refuses the plan in two ways when a live resource still blocks it:
#   cannot delete ... "target" ... while <type> "blocker" still references it
#   cannot delete ... "target": retained <type> "blocker" has redacted credentials...
defer_blocked_plan() {
  local yaml="$1"
  local errfile="$2"
  local target blocker
  target="$(sed -n 's/.*cannot delete [^"]*"\([^"]*\)".*/\1/p' "$errfile")"
  blocker="$(sed -n 's/.*while [^"]*"\([^"]*\)" still references it.*/\1/p' "$errfile")"
  if [[ -z "$blocker" ]]; then
    blocker="$(sed -n 's/.*retained [^"]*"\([^"]*\)".*/\1/p' "$errfile")"
  fi
  target="${target%%$'\n'*}"
  blocker="${blocker%%$'\n'*}"
  if [[ "$dry_run" != "1" || -z "$target" || -z "$blocker" ]]; then
    return 1
  fi
  if [[ "$target" != sts-lab05-* || "$target" == sts-lab0[1-4]* ]]; then
    return 1
  fi
  if [[ "$planned_delete_refs" != *" $blocker "* ]]; then
    return 1
  fi
  deferred_plans=$((deferred_plans + 1))
  echo "$yaml: delete plan deferred"
  echo "  DELETE  ref=$target"
  echo "  blocked by $blocker, already listed for deletion in this cleanup"
  echo "  A real run deletes that resource first, then plans this file."
  remember_ref "$target"
  return 0
}

# Every change must be one of the named Lab 05 resources. Anything else,
# including the shared directory and other labs, stops the script.
assert_lab05_plan() {
  local plan="$1"
  if jq -e '
    all(.changes[]?;
      (.resource_ref | type == "string")
      and (.resource_ref | startswith("sts-lab05-"))
      and (.resource_ref | test("^sts-lab0[1-4]") | not)
      and (
        .resource_type == "ai_gateway_model"
        or .resource_type == "ai_gateway_auth_strategy"
        or .resource_type == "ai_gateway_model_provider"
        or .resource_type == "ai_gateway_vault"
        or .resource_type == "ai_gateway_config_store"
        or .resource_type == "ai_gateway_config_store_secret"
      )
    )
  ' "$plan" >/dev/null; then
    return 0
  fi
  echo "Refusing to continue. This plan is not limited to Lab 05 gateway resources:" >&2
  jq -r '.changes[]? | "  \(.action)  \(.resource_type)  \(.resource_ref)  \(.id)"' "$plan" >&2
  exit 1
}

show_plan() {
  local yaml="$1"
  local plan="$2"
  local count
  count="$(jq -r '.summary.total_changes // 0' "$plan")"
  echo "$yaml: $count to delete"
  if [[ "$count" == "0" ]]; then
    echo "  nothing to delete"
    return 0
  fi
  jq -r '.changes[]? | "  \(.action)  \(.resource_type)  ref=\(.resource_ref)  id=\(.id)"' "$plan"
}

delete_file() {
  local yaml="$1"
  local plan log ref
  plan="$(mktemp)"
  log="$(mktemp)"
  if ! kongctl plan \
    --mode delete \
    --filename "$yaml" \
    --output-file "$plan" >"$log" 2>&1; then
    if defer_blocked_plan "$yaml" "$log"; then
      rm -f "$plan" "$log"
      return 0
    fi
    cat "$log" >&2
    rm -f "$plan" "$log"
    exit 1
  fi
  rm -f "$log"
  assert_lab05_plan "$plan"
  show_plan "$yaml" "$plan"
  while IFS= read -r ref; do
    if [[ -n "$ref" ]]; then
      remember_ref "$ref"
    fi
  done < <(jq -r '.changes[]?.resource_ref // empty' "$plan")
  if [[ "$dry_run" == "0" ]]; then
    local changes
    changes="$(jq -r '.summary.total_changes // 0' "$plan")"
    if [[ "$changes" != "0" ]]; then
      kongctl delete \
        --plan "$plan" \
        --auto-approve
    fi
  fi
  rm -f "$plan"
}

delete_openai_secret() {
  local store_id present
  store_id="$(kongctl get ai-gateway config-stores \
    --gateway-id "$AI_GATEWAY_ID" \
    --output json \
    --jq '[.[] | select(.name == "sts-lab05-config-store") | .id][0] // ""' \
    --jq-raw-output)"
  if [[ -z "$store_id" || "$store_id" == "null" ]]; then
    echo "sts-lab05-openai-auth-header: config store already absent"
    return 0
  fi
  present="$(kongctl get ai-gateway config-stores "$store_id" secrets \
    --gateway-id "$AI_GATEWAY_ID" \
    --output json \
    --jq '[.[] | select(.key == "sts-lab05-openai-auth-header")] | length')"
  if [[ "$present" == "0" ]]; then
    echo "sts-lab05-openai-auth-header: already absent"
    return 0
  fi
  echo "DELETE  ai_gateway_config_store_secret  ref=sts-lab05-openai-auth-header  store=$store_id"
  if [[ "$dry_run" == "1" ]]; then
    return 0
  fi
  kongctl api delete \
    "/v1/ai-gateways/${AI_GATEWAY_ID}/config-stores/${store_id}/secrets/sts-lab05-openai-auth-header" \
    >/dev/null
  echo "sts-lab05-openai-auth-header: deleted"
}

# The id written in step 7 selects the IdP. Issuer and display name are checks
# on that id, not a search. Without the file, this does not guess.
delete_trusted_idp() {
  local id_file dir_name dir_id idp_id err idp_json issuer display
  id_file="plans/sts-lab05-entra-id.id"
  if [[ ! -f "$id_file" ]]; then
    echo "trusted IdP: no saved id at $id_file"
    echo "Automatic deletion was skipped. A missing creation id is not replaced with a search by issuer or display name."
    return 0
  fi
  idp_id="$(tr -d '[:space:]' <"$id_file")"
  if [[ ! "$idp_id" =~ ^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$ ]]; then
    echo "Refusing to delete. $id_file does not contain a Trusted IdP UUID." >&2
    exit 1
  fi

  # kongctl 1.28.1 prints `get id directory` as pretty JSON and does not
  # apply --jq. Read the name and id with jq after the command returns.
  dir_json="$(kongctl get id directory --output json)"
  dir_name="$(jq -r 'if type == "array" then ([.[] | select(.name == "default")][0].name // "") else (.name // "") end' <<<"$dir_json")"
  if [[ "$dir_name" != "default" ]]; then
    echo "Refusing to continue: Identity directory name is '$dir_name', not default." >&2
    exit 1
  fi
  dir_id="$(jq -r 'if type == "array" then ([.[] | select(.name == "default")][0].id // "") else (.id // "") end' <<<"$dir_json")"
  if [[ ! "$dir_id" =~ ^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$ ]]; then
    echo "Refusing to continue: the default Identity directory id is not a UUID." >&2
    exit 1
  fi

  err="$(mktemp)"
  if ! idp_json="$(kongctl get id trusted-idp "$idp_id" \
    --directory-name default \
    --output json 2>"$err")"; then
    if grep -Eqi 'not found|404|could not find|unknown' "$err"; then
      echo "sts-lab05-entra-id: already absent ($idp_id)"
      rm -f "$err"
      return 0
    fi
    cat "$err" >&2
    rm -f "$err"
    echo "Could not read Trusted IdP $idp_id. It was not deleted." >&2
    exit 1
  fi
  rm -f "$err"

  issuer="$(jq -r '.issuer_url // ""' <<<"$idp_json")"
  display="$(jq -r '.display_name // ""' <<<"$idp_json")"
  if [[ "$issuer" != "$STS_LAB05_ENTRA_ISSUER" || "$display" != "Microsoft Entra ID" ]]; then
    echo "Refusing to delete $idp_id. Issuer or display name does not match Lab 05." >&2
    exit 1
  fi

  echo "DELETE  identity_trusted_idp  ref=sts-lab05-entra-id  id=$idp_id"
  if [[ "$dry_run" == "1" ]]; then
    return 0
  fi
  if ! kongctl api delete "/v2/directories/${dir_id}/trusted-idps/${idp_id}"; then
    echo "The Trusted IdP was not deleted. Associated principals can block deletion." >&2
    echo "Remove only the principals you recognize, as described in steps/11-cleanup.md, then run this script again." >&2
    exit 1
  fi
  echo "sts-lab05-entra-id: deleted"
}

delete_file config/07-model-jit.yaml
delete_file config/04-model.yaml
delete_file config/06-auth-strategy-jit.yaml
delete_file config/03-auth-strategy.yaml
delete_file config/02-provider.yaml
delete_openai_secret
delete_trusted_idp

if [[ "$dry_run" == "1" ]]; then
  echo "Dry run only. No resource was deleted. plans/, artifacts/, and .env were kept."
  if [[ "$deferred_plans" != "0" ]]; then
    echo "Deferred files were not planned because an earlier Lab 05 resource still exists. The real cleanup deletes that resource first."
  fi
  exit 0
fi

rm -rf plans artifacts out
echo "Local generated files removed. Shared .env was kept. The default Identity directory was kept. The Config Store was kept. The OpenAI secret was removed. JIT principals were not deleted."
