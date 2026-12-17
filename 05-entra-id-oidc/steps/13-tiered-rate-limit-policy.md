# Step 13. Role-based rate limit

Create the Rate Limiting Advanced policy `sts-lab05-tiered-rate-limit` using `config/08-policy-tiered-rate-limit.yaml`. No model uses the policy until step 14.

One CEL expression selects the limit:

```cel
"ai.premium" in principal.metadata.roles ? 10 : 3
```

If `roles` contains `ai.premium`, the expression returns 10. If the array is present but does not contain `ai.premium`, it returns 3. If the expression cannot be evaluated, Kong uses the static limit of 3.

| Role | Individual request limit |
|---|---:|
| `ai.standard` | 3 requests per 60-second window |
| `ai.premium` | 10 requests per 60-second window |

Users in the same tier receive the same limit, but each principal has its own counter.

| Setting | Purpose |
|---|---|
| `identifier: principal` | Keeps a separate counter for each principal. |
| `limit: [3]` | Static fallback. |
| `expressions.limit` | Selects the limit from principal metadata for each request. |
| `window_size: [60]` | Sets a 60-second window. |
| `window_type: fixed` | Uses fixed windows. A new window starts the counter again. |
| `namespace` | Keeps these counters separate from those of other policies. |
| `strategy: local` | Stores counters on the single Data Plane node used in the lab. Counters are not shared across nodes. |
| `global: false` | Runs the policy only on models that reference it. |

## Commands to preview changes

```bash
set -a
source "$LABS_DIR/.env"
set +a

mkdir -p "$LABS_DIR/05-entra-id-oidc/plans"

kongctl plan \
  --mode apply \
  --filename "$LABS_DIR/05-entra-id-oidc/config/08-policy-tiered-rate-limit.yaml" \
  --output-file "$LABS_DIR/05-entra-id-oidc/plans/tiered-rate-limit.apply-plan.json" &&
jq '.changes // []' "$LABS_DIR/05-entra-id-oidc/plans/tiered-rate-limit.apply-plan.json"
```

On a fresh run, the plan creates only `sts-lab05-tiered-rate-limit`. Check `config.identifier` and `expressions.limit` before applying. If `expressions` is missing, check that you are using `kongctl` 1.28.1. If there are no changes, skip apply and verify the live policy.

## Commands to apply changes

```bash
kongctl apply \
  --plan "$LABS_DIR/05-entra-id-oidc/plans/tiered-rate-limit.apply-plan.json" \
  --auto-approve \
  --output json
```

## Commands to verify configuration

```bash
kongctl get ai-gateway policies \
  --gateway-id "$AI_GATEWAY_ID" \
  sts-lab05-tiered-rate-limit \
  --output json \
  --jq '{name, type, enabled, global, config, expressions}'
```

Confirm the policy is enabled, `type` is `rate-limiting-advanced`, and `global` is `false`. Check the settings and expression above, then attach the policy in [step 14](14-tiered-model-and-testing.md).

## References

- [Configure dynamic Policy config with CEL](https://developer.konghq.com/ai-gateway/configure-dynamic-plugin-config-with-cel/)
- [Rate Limiting Advanced policy](https://developer.konghq.com/ai-gateway/policies/rate-limiting-advanced/)
