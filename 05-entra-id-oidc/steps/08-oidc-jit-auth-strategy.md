# Step 8. OIDC auth strategy with Just-in-Time provisioning

`config/06-auth-strategy-jit.yaml` creates `sts-lab05-entra-oidc-jit` without changing the scenario 1 strategy. It validates the same Entra ID tokens and adds principal resolution.

| Field | Value | Purpose |
|---|---|---|
| `cache_tokens_salt` | `sts-lab05-entra-oidc-jit-cache-salt` | Keeps this strategy's token cache separate from scenario 1. |
| `principals.enabled` | `true` | After the token is valid, look up a principal. |
| `principals.directory` | `default` | The shared directory prepared in step 7. |
| `principals.error_on_miss` | `true` | If the lookup does not yield a principal, return 401. |
| `principals.jit.all_claims` | `true` | Send every verified claim to Kong Identity. |

`all_claims` passes every verified claim, including `name`, `email`, and `roles`. The Trusted IdP from step 7 maps those claims. The IdP, not the strategy, creates the principal if needed. `consumer_optional` still refers to AI Consumers. It does not bypass a failed principal lookup.

## Commands to preview changes

Before applying, confirm step 7 returned `jit_provisioning_enabled: true` and the Data Plane is on runtime 2.3.0 or newer.

```bash
set -a
source "$LABS_DIR/.env"
set +a

export STS_LAB05_ENTRA_ISSUER="https://login.microsoftonline.com/${STS_LAB05_ENTRA_TENANT_ID}/v2.0"

mkdir -p "$LABS_DIR/05-entra-id-oidc/plans"

kongctl plan \
  --mode apply \
  --filename "$LABS_DIR/05-entra-id-oidc/config/06-auth-strategy-jit.yaml" \
  --output-file "$LABS_DIR/05-entra-id-oidc/plans/auth-strategy-jit.apply-plan.json"
```

On a fresh run, the plan creates only `sts-lab05-entra-oidc-jit`. Check its principal settings against the table above.

## Commands to apply changes

```bash
kongctl apply \
  --plan "$LABS_DIR/05-entra-id-oidc/plans/auth-strategy-jit.apply-plan.json" \
  --auto-approve \
  --output json
```

## Commands to verify configuration

```bash
kongctl get ai-gateway auth-strategies \
  --gateway-id "$AI_GATEWAY_ID" \
  --output json \
  --jq '[.[] | select(.name | startswith("sts-lab05-entra-oidc")) | {name, principals: .config.principals, salt: .config.cache_tokens_salt}]'
```

Expect both strategies with different cache salts. Only `sts-lab05-entra-oidc-jit` has `principals.enabled: true`. Step 9 attaches it to `/jit/v1` and checks Data Plane sync.

## References

- [OpenID Connect authentication with AI Gateway 2.0](https://developer.konghq.com/ai-gateway/openid-connect/)
- [AI Gateway 2.3.0 changelog](https://developer.konghq.com/ai-gateway/changelog/)
