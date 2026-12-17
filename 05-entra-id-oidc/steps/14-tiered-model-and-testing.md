# Step 14. Tiered model and rate limit tests

Publish `sts-lab05-chat-tiered` without changing the existing models. It reuses the OpenAI provider and JIT auth strategy, and attaches the policy from step 13.

| Setting | Value |
|---|---|
| Route | `/tiered/v1` |
| Client model name | `sts-lab05-chat-tiered` |
| Upstream target | `gpt-4o-mini` |
| Provider | `sts-lab05-openai` |
| Auth strategy | `sts-lab05-entra-oidc-jit` |
| Policy | `sts-lab05-tiered-rate-limit` |

## Commands to preview changes

```bash
set -a
source "$LABS_DIR/.env"
set +a

mkdir -p "$LABS_DIR/05-entra-id-oidc/plans"

kongctl plan \
  --mode apply \
  --filename "$LABS_DIR/05-entra-id-oidc/config/09-model-tiered.yaml" \
  --output-file "$LABS_DIR/05-entra-id-oidc/plans/model-tiered.apply-plan.json" &&
jq '.changes // []' "$LABS_DIR/05-entra-id-oidc/plans/model-tiered.apply-plan.json"
```

On a fresh run, the plan creates only `sts-lab05-chat-tiered`. Check that it references the JIT strategy and `sts-lab05-tiered-rate-limit`. If there are no changes, skip apply and verify the live model.

## Commands to apply changes

```bash
kongctl apply \
  --plan "$LABS_DIR/05-entra-id-oidc/plans/model-tiered.apply-plan.json" \
  --auto-approve \
  --output json
```

## Commands to verify configuration

```bash
kongctl get ai-gateway models \
  --gateway-id "$AI_GATEWAY_ID" \
  --output json \
  --jq '[.[] | select(.name | startswith("sts-lab05-chat")) | {name, path: .config.route.paths, auth: .access.auth_strategies, policies}]'
```

| Name | Path | Auth strategy | Policy |
|---|---|---|---|
| `sts-lab05-chat` | `/v1` | `sts-lab05-entra-oidc` | none |
| `sts-lab05-chat-jit` | `/jit/v1` | `sts-lab05-entra-oidc-jit` | none |
| `sts-lab05-chat-tiered` | `/tiered/v1` | `sts-lab05-entra-oidc-jit` | `sts-lab05-tiered-rate-limit` |

## Check Data Plane sync

```bash
kongctl get ai-gateway nodes \
  --gateway-id "$AI_GATEWAY_ID" \
  --output json \
  --jq '.[] | {hostname, sync: .config_sync.state}'
```

Wait for `STATE_IN_SYNC` before testing.

## Open WebUI connection

As an Open WebUI administrator, add a third external connection. Open the same **Settings** path as [step 6](06-oidc-model-and-testing.md#open-webui-connection): click the avatar in the bottom-left corner, select **Settings**, then **AI** > **Connections**, and press the button that adds a connection.

| Field | Value |
|---|---|
| Connection type | External |
| URL | `http://host.docker.internal:8000/tiered/v1` |
| Authentication | OAuth |
| API type | Chat Completions |
| Forward cookies | Disabled |
| Headers | Empty |
| Model ID | `sts-lab05-chat-tiered` |
| Prefix ID | Empty |
| Provider | Default |

If you use a different Data Plane port, replace `8000`. Enter the **Model ID**, press **+**, then press **Save**. Do not sync the model list. Keep the first two connections.

## Turn off automatic model tasks

Kong counts HTTP requests, not chat messages. Open WebUI can send extra requests for titles, follow-ups, and other background tasks, so a standard user may hit the limit after only one or two messages.

Before testing, open that same **Settings** dialog: click the avatar in the bottom-left corner and select **Settings**. Open **System Model** (called **Task Model** in some versions). It is an admin page in that dialog. Turn off these switches and save:

| Section | Switch |
|---|---|
| Chats | Title Generation |
| Chats | Follow Up Generation |
| Chats | Tags Generation |
| Search | Retrieval Query Generation |
| Input | Autocomplete Generation, if the switch is on |

## Test both tiers

For each user below, sign in, select `sts-lab05-chat-tiered`, and send short prompts such as `Reply with one word: OK`. Send the prompts close together in the same fixed 60-second window.

| Test account | Successful requests | First rejected request |
|---|---|---|
| User 2 (`ai.standard`) | 1–3 | 4 → HTTP 429 |
| User 1 (`ai.premium`) | 1–10 | 11 → HTTP 429 |

The users have separate counters. If a sequence crosses a window boundary, the count resets. Let the current window end and retry that user's test.

If Open WebUI shows only an error message, open the browser's **Network** panel and inspect the response body or streamed error for the chat request. The browser calls Open WebUI; Kong's `429 Too Many Requests` may appear in the error even if the status on the browser request is different. If the error does not include the upstream status, check the Data Plane access log for `POST /tiered/v1/chat/completions` returning `429`.

## Change a user's consumption tier

Run the [principal query from step 11](11-entra-app-roles.md#check-metadata-and-group-membership) for User 2 and note `id`, `created_at`, and `updated_at` before changing the assignment.

1. In Entra ID, open **Enterprise applications > Kong AI Gateway > Users and groups**. Assign **AI Premium** to User 2 and remove their **AI Standard** assignment.
2. Sign out of Open WebUI and sign back in as User 2. Send a prompt on `sts-lab05-chat-jit` to refresh the principal without using the tiered model's limit. If the roles are still stale, follow the [cache and token refresh instructions in step 11](11-entra-app-roles.md#refresh-each-users-token-and-principal).
3. Rerun the principal query. `metadata.roles` should be `["ai.premium"]`. The principal's `id` and `created_at` stay the same; `updated_at` changes.
4. Rerun the [group membership check](11-entra-app-roles.md#check-metadata-and-group-membership).

| Group | Members |
|---|---|
| `ai.premium` | User 1 and User 2 |
| `ai.standard` | Empty |

JIT adds the new membership and removes the old one. The next requests on `sts-lab05-chat-tiered` use the premium limit without changes to the Kong policy, auth strategy, or model. No second limit test is needed.

See the [tiered model in Explorer](10-observability-and-user-attribution.md#after-the-tiered-model), or continue to [optional cleanup](15-cleanup.md).

## References

- [Open WebUI system model and task switches](https://docs.openwebui.com/features/models/model-settings/)
- [Configure dynamic Policy config with CEL](https://developer.konghq.com/ai-gateway/configure-dynamic-plugin-config-with-cel/)
