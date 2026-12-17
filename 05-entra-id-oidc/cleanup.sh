#!/usr/bin/env bash
# Removes Lab 05 gateway resources and its OpenAI secret and, when its
# creation id is on disk, the Lab 05 Trusted IdP. Keeps the Config Store.
# Does not delete the Identity directory, JIT principals, Identity groups,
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

# Delete the tiered model before its policy, and all models before auth
# strategies and the provider.
manifests=(
  config/09-model-tiered.yaml
  config/08-policy-tiered-rate-limit.yaml
  config/07-model-jit.yaml
  config/04-model.yaml
  config/06-auth-strategy-jit.yaml
  config/03-auth-strategy.yaml
  config/02-provider.yaml
)
for yaml in "${manifests[@]}"; do
  if [[ ! -f "$yaml" ]]; then
    echo "Missing $yaml. Cleanup only plans the Lab 05 files in config/." >&2
    exit 1
  fi
done

work_dir="$(mktemp -d)"
trap 'rm -rf -- "$work_dir"' EXIT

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
  [[ "$dry_run" == "1" ]] || return 1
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
  [[ "$target" == sts-lab05-* && -n "$blocker" ]] || return 1
  [[ "$planned_delete_refs" == *" $blocker "* ]] || return 1
  deferred_plans=$((deferred_plans + 1))
  echo "$yaml: delete plan deferred"
  echo "  DELETE  ref=$target"
  echo "  blocked by $blocker, already listed for deletion in this cleanup"
  echo "  A real run deletes that resource first, then plans this file."
  remember_ref "$target"
  return 0
}

# The Config Store is kept. Its lab secret is deleted separately via the API.
# Every declarative change must delete a Lab 05 gateway resource.
assert_lab05_plan() {
  local plan="$1"
  if jq -e '
    type == "object" and ((.changes // []) | type == "array") and all(.changes[]?;
      .action == "DELETE"
      and (.resource_ref | startswith("sts-lab05-"))
      and (
        .resource_type == "ai_gateway_model"
        or .resource_type == "ai_gateway_policy"
        or .resource_type == "ai_gateway_auth_strategy"
        or .resource_type == "ai_gateway_model_provider"
        or .resource_type == "ai_gateway_vault"
      )
    )
  ' "$plan" >/dev/null; then
    return 0
  fi
  echo "Refusing to continue. Expected a delete plan limited to Lab 05 gateway resources:" >&2
  jq -r '.changes[]? | "  \(.action)  \(.resource_type)  \(.resource_ref)  \(.id)"' "$plan" >&2
  exit 1
}

delete_file() {
  local yaml="$1"
  local plan="$work_dir/plan.json" log="$work_dir/plan.log" count ref
  : >"$plan"
  if ! kongctl plan \
    --mode delete \
    --filename "$yaml" \
    --output-file "$plan" >"$log" 2>&1; then
    defer_blocked_plan "$yaml" "$log" && return 0
    cat "$log" >&2
    exit 1
  fi
  assert_lab05_plan "$plan"
  count="$(jq '.changes | length' "$plan")"
  echo "$yaml: $count to delete"
  if [[ "$count" == "0" ]]; then
    echo "  nothing to delete"
    return 0
  fi

  jq -r '.changes[] | "  \(.action)  \(.resource_type)  ref=\(.resource_ref)  id=\(.id)"' "$plan"
  if [[ "$dry_run" == "1" ]]; then
    while IFS= read -r ref; do
      remember_ref "$ref"
    done < <(jq -r '.changes[].resource_ref' "$plan")
  else
    kongctl delete --plan "$plan" --auto-approve
  fi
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
  local id_file dir_id idp_id idp_json issuer display
  local err="$work_dir/idp.log"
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

  dir_id="$(kongctl get id directory default --output json \
    | jq -r 'select(.name == "default") | .id // empty')"
  if [[ ! "$dir_id" =~ ^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$ ]]; then
    echo "Refusing to continue: the default Identity directory id is not a UUID." >&2
    exit 1
  fi

  if ! idp_json="$(kongctl get id trusted-idp "$idp_id" \
    --directory-name default \
    --output json 2>"$err")"; then
    if grep -Eqi 'not found|404|could not find' "$err"; then
      echo "sts-lab05-entra-id: already absent ($idp_id)"
      return 0
    fi
    cat "$err" >&2
    echo "Could not read Trusted IdP $idp_id. It was not deleted." >&2
    exit 1
  fi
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
    echo "If Konnect reports a principal dependency, see Trusted IdP cleanup in steps/15-cleanup.md." >&2
    exit 1
  fi
  echo "sts-lab05-entra-id: deleted"
}

for yaml in "${manifests[@]}"; do
  delete_file "$yaml"
done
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
echo "Local generated files removed. The Config Store was not deleted; the Lab 05 OpenAI secret is absent. Shared .env, the default Identity directory, JIT principals, and Identity groups were kept."
