# Step 6. OIDC model and scenario 1

Publish `sts-lab05-chat`, test that the route rejects unauthenticated requests, then call it from Open WebUI with your Microsoft session. Complete steps 3–5 first and have `PROXY` and `AI_GATEWAY_ID` in `$LABS_DIR/.env`.

`config/04-model.yaml` connects the client model to OpenAI:

| Setting | Value |
|---|---|
| Route | `/v1` |
| Client model name | `sts-lab05-chat` |
| Upstream target | `gpt-4o-mini` |
| Provider | `sts-lab05-openai` |
| Auth strategy | `sts-lab05-entra-oidc` |
| Format | OpenAI |
| Capability | `generate` |
| Policies | empty |

## Commands to preview changes

```bash
set -a
source "$LABS_DIR/.env"
set +a

mkdir -p "$LABS_DIR/05-entra-id-oidc/plans"

kongctl plan \
  --mode apply \
  --filename "$LABS_DIR/05-entra-id-oidc/config/04-model.yaml" \
  --output-file "$LABS_DIR/05-entra-id-oidc/plans/model.apply-plan.json"
```

On a fresh run, the plan creates only `sts-lab05-chat`.

## Commands to apply changes

```bash
kongctl apply \
  --plan "$LABS_DIR/05-entra-id-oidc/plans/model.apply-plan.json" \
  --auto-approve \
  --output json
```

## Commands to verify configuration

```bash
kongctl get ai-gateway models \
  --gateway-id "$AI_GATEWAY_ID" \
  sts-lab05-chat \
  --output json \
  --jq '{name, path: .config.route.paths, target: .targets[0].name, provider: .targets[0].provider, policies, auth: .access.auth_strategies}'
```

`path` includes `/v1`. `target` is `gpt-4o-mini`. `provider` is `sts-lab05-openai`. `policies` is `[]` or `null`. `auth` includes `sts-lab05-entra-oidc`.

## Check Data Plane sync

Wait until `sync` is `STATE_IN_SYNC` before calling the proxy. A 404 immediately after apply usually means the Data Plane has not received the route yet.

```bash
kongctl get ai-gateway nodes \
  --gateway-id "$AI_GATEWAY_ID" \
  --output json \
  --jq '.[] | {hostname, version, compatibility: .compatibility_status.state, sync: .config_sync.state}'
```

## HTTP test requests

Use these tests without a real token. The Open WebUI test below covers the successful request.

**No token.** Expect HTTP 401. The body is saved in `artifacts/06-missing.json`.

```bash
mkdir -p "$LABS_DIR/05-entra-id-oidc/artifacts"

curl --silent --show-error --max-time 60 \
  --output "$LABS_DIR/05-entra-id-oidc/artifacts/06-missing.json" \
  --write-out 'HTTP status: %{http_code}\n' \
  "$PROXY/v1/chat/completions" \
  --header 'Content-Type: application/json' \
  --data '{"model":"sts-lab05-chat","messages":[{"role":"user","content":"Reply with one word: OK"}],"max_tokens":8}'
```

**Invalid token.** The value `invalid` is not a secret and is not a JWT. Expect HTTP 401. The body is saved in `artifacts/06-invalid.json`.

```bash
curl --silent --show-error --max-time 60 \
  --output "$LABS_DIR/05-entra-id-oidc/artifacts/06-invalid.json" \
  --write-out 'HTTP status: %{http_code}\n' \
  "$PROXY/v1/chat/completions" \
  --header 'Content-Type: application/json' \
  --header 'Authorization: Bearer invalid' \
  --data '{"model":"sts-lab05-chat","messages":[{"role":"user","content":"Reply with one word: OK"}],"max_tokens":8}'
```

**From inside Open WebUI.** Test that the container can reach Kong before adding the connection. Use `host.docker.internal` because `localhost` inside the container points to the container itself. If your Data Plane uses a different port, change `8000` here and in the connection URLs.

```bash
docker exec open-webui curl -sS -i \
  --max-time 10 \
  http://host.docker.internal:8000/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{
    "model": "sts-lab05-chat",
    "messages": [
      {"role": "user", "content": "Hello"}
    ]
  }'
```

Read the failure before treating it as an authentication problem.

| Result | Meaning |
|---|---|
| Connection error or timeout | The container did not reach the Data Plane. On native Linux, check step 3, "Data Plane port on native Linux". |
| HTTP 404 | The request reached Kong. The route is missing or the Data Plane is not `STATE_IN_SYNC`. |
| HTTP 401 | The request reached Kong and the OIDC strategy rejected the call because it had no token. |

A 401 from this command looks like:

```http
HTTP/1.1 401 Unauthorized
WWW-Authenticate: Bearer realm="login.microsoftonline.com", error="invalid_token"
X-Kong-Response-Latency: 8
```

The latency value is illustrative. The `401` with a Bearer challenge is the result to look for.

## Open WebUI connection

Sign in as the administrator. On a new volume, that is the first Entra ID user from step 2. Open WebUI does not show this connection form until that account is signed in.

1. Click the avatar in the bottom-left corner.
2. Select **Settings**.
3. In the left menu, under the configuration group titled **AI**, select **Connections**.
4. Press the button that adds a new connection.

Fill the new connection as an external OpenAI-compatible endpoint. Do not set an API key and do not add an `Authorization` header. Authentication **OAuth** tells Open WebUI to forward the access token from the Microsoft session.

| Field | Value |
|---|---|
| Connection type | External |
| URL | `http://host.docker.internal:8000/v1` |
| Authentication | OAuth |
| API type | Chat Completions |
| Forward cookies | Disabled |
| Headers | Empty |
| Model ID | `sts-lab05-chat` |
| Prefix ID | Empty |
| Provider | Default |

Type `sts-lab05-chat` in **Model ID**, then press **+**. The **+** confirms that entry. Pressing **Save** before **+** leaves the model ID out of the connection. After the model ID appears as a confirmed entry, press **Save**.

Do not sync the model list. This route serves chat completions, not model discovery. Sync can show `OpenAI: Network Problem` and remove the manually added model ID even when chat works.

Sign in as the first Entra ID user if the session has expired. Select `sts-lab05-chat`. Send a short prompt.

## Expected results

The unauthenticated checks return `401`, but the signed-in user gets an assistant reply. In step 10, the request appears under `sts-lab05-chat` without a principal. Keep this connection for the comparison with scenario 2.

## References

- [Open WebUI SSO](https://docs.openwebui.com/features/authentication-access/auth/sso/)
