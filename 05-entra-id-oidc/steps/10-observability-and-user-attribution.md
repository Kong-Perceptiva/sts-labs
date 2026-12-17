# Step 10. Observability and user attribution

Compare how Konnect attributes the requests from step 9. You need requests on both models and JIT requests from both test accounts. This step makes no configuration changes. Once step 14 is complete, you can return to [After the tiered model](#after-the-tiered-model) to compare all three.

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

Continue to [step 11](11-entra-app-roles.md) to create and assign the app roles.

## What the comparison shows

| Idea | Where it happens |
|---|---|
| Authentication | The auth strategy checks the token signature, issuer, audience, and expiry. All three models do this. |
| Authorization | `scopes_required` requires `ai.invoke`. A valid token without that scope is rejected. |
| Identity provisioning | The Trusted IdP creates a principal from the token. Only the JIT strategy asks for that. |
| Request limits | Step 13 adds one policy. Step 14 attaches it to `sts-lab05-chat-tiered` only. The limit comes from the principal's `roles` metadata. |
| Observability | Konnect records the call either way. The Principal dimension is filled only when the request had a principal. |

## After the tiered model

After testing `sts-lab05-chat-tiered` in step 14, open Explorer again. Use the traffic from those tests.

| Control | Value |
|---|---|
| Data source | LLM usage |
| Metric | Request count |
| Dimension | Principal |
| Filter | AI gateway model `sts-lab05-chat-tiered` |
| Time range | Last hour |

To explore client errors recorded in this view, filter **Status code (grouped)** to 4xx. That group does not isolate rate-limit responses. Use the response checks in step 14 to confirm a specific `429`.

The Trusted IdP is shared by scenarios 2 and 3. A principal resolved on `/jit/v1` or `/tiered/v1` can carry `roles` and Identity group membership. The rate limit policy runs only on `sts-lab05-chat-tiered`.

## Three capabilities

| Capability | Basic OIDC | OIDC + JIT | OIDC + JIT + tiered limits |
|---|---|---|---|
| Corporate SSO | Yes | Yes | Yes |
| Individual API keys | No | No | No |
| Manually created AI Consumers | No | No | No |
| Automatic Principal provisioning | No | Yes | Yes |
| Individual request attribution | No | Yes | Yes |
| Corporate role-based request limits | No | No | Yes |
| Individual rate limit counters | No | No | Yes |

## References

- [OIDC attribution for AI cost management](https://developer.konghq.com/ai-cost-management/oidc-attribution/)
- [Observability in AI Management](https://developer.konghq.com/ai-management/observability/)
