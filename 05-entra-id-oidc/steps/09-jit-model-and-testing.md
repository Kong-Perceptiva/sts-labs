# Step 9. JIT model and two-user test

After step 8, publish `sts-lab05-chat-jit` beside `sts-lab05-chat`. The new model uses the same OpenAI provider and `gpt-4o-mini` target, but a separate route and JIT strategy. Keep the first Open WebUI connection for the comparison.

## Commands to preview changes

```bash
set -a
source "$LABS_DIR/.env"
set +a

mkdir -p "$LABS_DIR/05-entra-id-oidc/plans"

kongctl plan \
  --mode apply \
  --filename "$LABS_DIR/05-entra-id-oidc/config/07-model-jit.yaml" \
  --output-file "$LABS_DIR/05-entra-id-oidc/plans/model-jit.apply-plan.json"
```

On a fresh run, the plan creates only `sts-lab05-chat-jit`.

## Commands to apply changes

```bash
kongctl apply \
  --plan "$LABS_DIR/05-entra-id-oidc/plans/model-jit.apply-plan.json" \
  --auto-approve \
  --output json
```

## Commands to verify configuration

```bash
kongctl get ai-gateway models \
  --gateway-id "$AI_GATEWAY_ID" \
  --output json \
  --jq '[.[] | select(.name | startswith("sts-lab05-chat")) | {name, path: .config.route.paths, auth: .access.auth_strategies}]'
```

The two rows are:

| Name | Path | Auth strategy |
|---|---|---|
| `sts-lab05-chat` | `/v1` | `sts-lab05-entra-oidc` |
| `sts-lab05-chat-jit` | `/jit/v1` | `sts-lab05-entra-oidc-jit` |

## Check Data Plane sync

```bash
kongctl get ai-gateway nodes \
  --gateway-id "$AI_GATEWAY_ID" \
  --output json \
  --jq '.[] | {hostname, version, compatibility: .compatibility_status.state, sync: .config_sync.state}'
```

Wait for `STATE_IN_SYNC`.

## HTTP test requests

Negative checks for the new path. The bodies are saved under `artifacts/`. A real access token is still not required.

**No token.** Expect HTTP 401.

```bash
mkdir -p "$LABS_DIR/05-entra-id-oidc/artifacts"

curl --silent --show-error --max-time 60 \
  --output "$LABS_DIR/05-entra-id-oidc/artifacts/09-missing.json" \
  --write-out 'HTTP status: %{http_code}\n' \
  "$PROXY/jit/v1/chat/completions" \
  --header 'Content-Type: application/json' \
  --data '{"model":"sts-lab05-chat-jit","messages":[{"role":"user","content":"Reply with one word: OK"}],"max_tokens":8}'
```

**Invalid token.** Expect HTTP 401.

```bash
curl --silent --show-error --max-time 60 \
  --output "$LABS_DIR/05-entra-id-oidc/artifacts/09-invalid.json" \
  --write-out 'HTTP status: %{http_code}\n' \
  "$PROXY/jit/v1/chat/completions" \
  --header 'Content-Type: application/json' \
  --header 'Authorization: Bearer invalid' \
  --data '{"model":"sts-lab05-chat-jit","messages":[{"role":"user","content":"Reply with one word: OK"}],"max_tokens":8}'
```

## Open WebUI connection

Add a second external connection using the scenario 1 settings from step 6, "Open WebUI connection", with these two changes:

| Field | Value |
|---|---|
| URL | `http://host.docker.internal:8000/jit/v1` |
| Model ID | `sts-lab05-chat-jit` |

Keep authentication set to **OAuth**. Open the same **Settings** path as step 6: avatar, **Settings**, **AI**, **Connections**, then the button that adds a connection. Type `sts-lab05-chat-jit` in **Model ID**, press **+** to confirm that entry, and then press **Save**. Do not sync the model list.

### First user

Using the same Microsoft session as step 6, select `sts-lab05-chat-jit` and send a short prompt. The model replies.

List principals in the shared directory and record the ID for the user who sent the prompt. Lab 4 rows are unrelated. If the access token did not include `name`, look for the subject identifier instead of a friendly name.

```bash
kongctl get id principals \
  --directory-name default \
  --page-size 100 \
  --output json \
  | jq '[.[] | {id, display_name}]'
```

Send another prompt on `sts-lab05-chat` to have a fresh request without a principal for the comparison.

### Second user

Open a private browser window. Sign in to `https://localhost:3000` as the second Entra ID user from step 2. If Open WebUI is open on a private IP, use that `https` origin instead. The first sign-in creates the Open WebUI account. It can stay pending, and the models stay hidden.

The administrator is the first user who signed in. In the original browser session, give the second account the admin role so it can open the models. This lab uses that role instead of separate model permissions.

1. Click the avatar in the bottom-left corner.
2. Select **Admin Panel**.
3. Open **Users**.
4. On the second test user's row, set the role to **Admin** and save.

Return to the private window and sign in again as that user. Select `sts-lab05-chat-jit`, send a prompt, and run the principal list again. Confirm the second account has a different principal ID.

## Expected results

Both `curl` commands return `401` before principal lookup. The two signed-in users get replies from `sts-lab05-chat-jit` and have different principals. On a repeat run, an existing principal can be reused instead of created again. The basic model still answers without attaching a principal. Step 10 compares the two models. Step 11 assigns the app roles, and step 12 explains the attributes stored on these principals.
