# Step 4. OpenAI provider

`config/02-provider.yaml` configures `sts-lab05-openai`, the vault `sts-lab05-vault`, and the secret `sts-lab05-openai-auth-header` in `sts-lab05-config-store`. Kong uses the vault reference to send `Bearer ` plus the OpenAI key upstream. This credential is separate from the Entra ID access token sent by Open WebUI.

## Commands to preview changes

The shared `.env` must contain `AI_GATEWAY_ID` and `OPENAI_API_KEY`. Plan the file even if the provider already exists: a partial run can leave it in place while other resources are missing. The plan does not include the secret value.

```bash
set -a
source "$LABS_DIR/.env"
set +a

mkdir -p "$LABS_DIR/05-entra-id-oidc/plans"

kongctl plan \
  --mode apply \
  --filename "$LABS_DIR/05-entra-id-oidc/config/02-provider.yaml" \
  --output-file "$LABS_DIR/05-entra-id-oidc/plans/provider.apply-plan.json"
```

Review the plan for changes to these four resources only. A fresh setup creates all four. After step 11, the Config Store is still present, so the plan should reuse it and recreate the secret, vault, and provider. If there are no changes, go straight to verification.

If the store is new, this warning is expected:

```text
Warning: Reference config.config_store_id=__REF__:sts-lab05-config-store#id will be resolved during execution
```

The vault needs the Config Store id, and that store does not exist yet. Apply creates the Config Store first, then replaces the placeholder with the real id.

## Commands to apply changes

Apply the saved plan in the same shell, with `OPENAI_API_KEY` still loaded. Do not add `--write-secrets`; it cannot be used with `--plan`.

```bash
kongctl apply \
  --plan "$LABS_DIR/05-entra-id-oidc/plans/provider.apply-plan.json" \
  --auto-approve \
  --output json
```

## Commands to verify configuration

`config/02-provider.yaml` writes the Authorization value `{vault://sts-lab05-vault/sts-lab05-openai-auth-header}`. The apply output shows that field as `[REDACTED]`. Konnect does not return the stored value, so this read prints `authorization` as `null`. `name` is `sts-lab05-openai` and `auth_type` is `basic`.

```bash
kongctl get ai-gateway model-providers \
  --gateway-id "$AI_GATEWAY_ID" \
  sts-lab05-openai \
  --output json \
  --jq '{
    name,
    auth_type: .config.auth.type,
    authorization: (.config.auth.headers[] | select(.name == "Authorization") | .value)
  }'
```

The secrets command takes the Config Store id, not its name. The name `sts-lab05-openai-auth-header` must be in the list. The OpenAI key must not be in the output.

```bash
config_store_id="$(kongctl get ai-gateway config-stores \
  --gateway-id "$AI_GATEWAY_ID" \
  --output json \
  | jq -er '.[] | select(.name == "sts-lab05-config-store") | .id')"

echo "Config Store id: $config_store_id"

kongctl get ai-gateway config-stores "$config_store_id" secrets \
  --gateway-id "$AI_GATEWAY_ID" \
  --output json
```

Expect `sts-lab05-openai-auth-header` in the secret list. The key itself is not returned. The provider has no model route until step 6, which checks Data Plane sync before sending traffic.
