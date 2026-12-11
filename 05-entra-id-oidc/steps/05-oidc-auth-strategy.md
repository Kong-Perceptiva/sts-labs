# Step 5. OIDC auth strategy

`config/03-auth-strategy.yaml` creates `sts-lab05-entra-oidc` for scenario 1. Kong validates Entra ID bearer tokens without resolving a Kong Identity principal.

| Setting | Value | Why |
|---|---|---|
| `issuer` | `STS_LAB05_ENTRA_ISSUER` | v2.0 issuer from step 2. |
| `auth_methods` | `bearer` | Open WebUI sends `Authorization: Bearer`. |
| `audience_claim` / `audience_required` | `aud` / Kong client ID | The token must be for the Kong API, not for Open WebUI. |
| `scopes_claim` / `scopes_required` | `scp` / `ai.invoke` | The delegated scope from step 2. |
| `consumer_optional` | `true` | A valid token with no AI Consumer is allowed through. |
| `cache_tokens_salt` | `sts-lab05-entra-oidc-cache-salt` | Separates this strategy's token cache from scenario 2. |
| `ssl_verify` | `true` | Checks TLS when Kong loads discovery and signing keys. |

`consumer_optional: true` allows a verified token without an AI Consumer. It does not allow requests without a valid token. The absence of a `principals` block is what keeps the Principal dimension empty.

## Commands to preview changes

Have the tenant ID and Kong client ID from step 2 in `$LABS_DIR/.env`.

```bash
set -a
source "$LABS_DIR/.env"
set +a

export STS_LAB05_ENTRA_ISSUER="https://login.microsoftonline.com/${STS_LAB05_ENTRA_TENANT_ID}/v2.0"
mkdir -p "$LABS_DIR/05-entra-id-oidc/plans"

kongctl plan \
  --mode apply \
  --filename "$LABS_DIR/05-entra-id-oidc/config/03-auth-strategy.yaml" \
  --output-file "$LABS_DIR/05-entra-id-oidc/plans/auth-strategy.apply-plan.json"
```

On a fresh run, the plan creates only `sts-lab05-entra-oidc`. Check the issuer, audience, and scope against the table above.

## Commands to apply changes

```bash
kongctl apply \
  --plan "$LABS_DIR/05-entra-id-oidc/plans/auth-strategy.apply-plan.json" \
  --auto-approve \
  --output json
```

## Commands to verify configuration

```bash
kongctl get ai-gateway auth-strategies \
  --gateway-id "$AI_GATEWAY_ID" \
  sts-lab05-entra-oidc \
  --output json \
  --jq '{
    name,
    type,
    issuer: .config.issuer,
    auth_methods: .config.auth_methods,
    audience_required: .config.audience_required,
    scopes_required: .config.scopes_required,
    consumer_optional: .config.consumer_optional,
    principals: .config.principals
  }'
```

Expect `type: openid-connect`, the `/v2.0` issuer, the Kong client ID as audience, and `ai.invoke` as the required scope. `consumer_optional` is `true` and `principals` is `null` or absent. Step 6 puts this strategy on a route and tests it.

## References

- [OpenID Connect authentication with AI Gateway 2.0](https://developer.konghq.com/ai-gateway/openid-connect/)
- [AI Auth Strategies](https://developer.konghq.com/ai-gateway/entities/ai-auth-strategy/)
