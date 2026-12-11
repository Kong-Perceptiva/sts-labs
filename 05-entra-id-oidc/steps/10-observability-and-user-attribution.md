# Step 10. Observability and user attribution

Compare how Konnect attributes the requests from step 9. You need requests on both models and JIT requests from both test accounts. This step makes no configuration changes.

## Compare requests by principal

Open Observability Explorer in Konnect and scope the view to this AI Gateway.

| Control | Value |
|---|---|
| Data source | LLM usage |
| Metric | Request count |
| Dimension | Principal |
| Time range | Last hour |

Filter to one model at a time. If the range is empty, send a prompt on each model and allow time for Konnect to ingest the requests.

| What you see | `sts-lab05-chat` | `sts-lab05-chat-jit` |
|---|---|---|
| Requests | Present | Present |
| Principal | Empty | The Entra ID user's display name |
| Second user | Still empty | A second principal, not the first user's row |

To explore tokens or cost, keep the `sts-lab05-chat-jit` filter and Principal dimension and change the metric. The values depend on the prompts and replies.

## What the comparison shows

| Idea | Where it happens |
|---|---|
| Authentication | The auth strategy checks the token signature, issuer, audience, and expiry. Both models do this. |
| Authorization | `scopes_required` requires `ai.invoke`. A valid token without that scope is rejected. This lab does not authorize by group, role, or consumption profile. |
| Identity provisioning | The Trusted IdP creates a principal from the token. Only the JIT strategy asks for that. |
| Observability | Konnect records the call either way. The Principal dimension is filled only when the request had a principal. |

## References

- [OIDC attribution for AI cost management](https://developer.konghq.com/ai-cost-management/oidc-attribution/)
