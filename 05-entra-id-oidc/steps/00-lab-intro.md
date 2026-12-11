# Lab 5. Corporate SSO and per-user AI attribution

Give employees access to an AI model with their Microsoft Entra ID accounts, without handing out API keys. Open WebUI is the chat client used in this lab. Kong AI Gateway checks each user's access token and keeps the OpenAI API key on the server side. One of the two routes also links each request to a Kong Identity principal, a record Konnect can use to attribute usage to the user.

## Beyond Open WebUI

Another client can call the same OpenAI-compatible chat endpoint. It needs permission to request Kong's delegated `ai.invoke` scope, described in step 2 under "Expose an API", and must send the resulting access token as `Authorization: Bearer <access-token>`. Signing users in is not enough: an ID token, a token for another API, or a shared API key does not meet that requirement.

- **Another chat UI, such as LibreChat.** LibreChat documents [Entra ID token reuse](https://www.librechat.ai/docs/configuration/authentication/OAuth2-OIDC/token-reuse) and [OpenID placeholders in headers for custom model endpoints](https://www.librechat.ai/docs/configuration/librechat_yaml/object_structure/custom_endpoint#headers). The token still needs to be requested for Kong, not LibreChat.
- **A custom browser app.** Microsoft's [MSAL.js example](https://learn.microsoft.com/en-us/entra/identity-platform/scenario-spa-call-api) shows how a single-page app calls a protected API with a signed-in user's access token. An internal AI portal can use that pattern to call Kong.
- **A desktop app.** Microsoft's [.NET WPF sample](https://learn.microsoft.com/en-us/samples/azure-samples/active-directory-dotnet-native-aspnetcore-v2/1-desktop-app-calls-web-api/) shows a desktop client using MSAL.NET to obtain a delegated token and call a protected API. The same client pattern applies to a desktop AI assistant.

These are examples to adapt, not additional setups covered by this lab.

## What the two routes demonstrate

Both routes validate the token's signature, issuer, audience, and expiry, and require `ai.invoke` to authorize the call. Neither requires an AI Consumer record for each user (`consumer_optional: true`). A missing or invalid token still returns `401`.

| Scenario | Model route | Principal in Konnect Observability |
|---|---|---|
| 1. OIDC only | `sts-lab05-chat` at `/v1` | Empty. Kong doesn't resolve a principal on this route. |
| 2. OIDC with Just-in-Time (JIT) provisioning | `sts-lab05-chat-jit` at `/jit/v1` | Kong resolves a principal for the signed-in user and provisions one if none matches. |

## How a request reaches OpenAI

Open WebUI sends the user's Entra ID access token to Kong. Kong calls OpenAI with a separate credential from its vault. Kong caches Entra ID's discovery metadata and public signing keys, so it can validate JWTs locally while that information is cached.

```mermaid
flowchart LR
  user[Corporate user]
  browser[Browser]
  webui[Open WebUI]
  entra[Microsoft Entra ID]
  dp[Kong AI Gateway Data Plane]
  identity[Kong Identity]
  obs[Konnect Observability]
  openai[OpenAI]

  user --> browser --> webui
  webui -->|OAuth sign-in and token exchange| entra
  webui -->|access token| dp
  dp -.->|OIDC discovery and JWKS, then cache| entra
  dp -->|scenario 2 principal lookup| identity
  dp -->|OpenAI API key from the vault| openai
  dp --> obs
```

### Scenario 1: SSO without principal resolution

```mermaid
sequenceDiagram
  actor User
  participant WebUI as Open WebUI
  participant Entra as Microsoft Entra ID
  participant Kong as AI Gateway Data Plane
  participant OpenAI

  Note over Kong,Entra: Fetch on cache miss or refresh
  Kong->>Entra: OIDC discovery and JWKS
  Entra-->>Kong: Public signing keys

  User->>WebUI: Choose Sign in with Microsoft
  WebUI-->>User: Redirect browser to Entra ID
  User->>Entra: Sign in
  Entra-->>WebUI: Return authorization code via browser
  WebUI->>Entra: Exchange authorization code
  Entra-->>WebUI: Access token for Kong with ai.invoke
  User->>WebUI: Prompt on sts-lab05-chat
  WebUI->>Kong: POST /v1/chat/completions, Bearer token
  Note over Kong: Validate the JWT locally
  Kong->>OpenAI: gpt-4o-mini with the vault credential
  OpenAI-->>Kong: Completion
  Kong-->>WebUI: Completion
  Note over Kong: Observability records the request without a principal
```

### Scenario 2: SSO with per-user attribution

Both routes stay active. The second route uses the same Entra ID session, but adds a principal lookup after the token checks.

```mermaid
sequenceDiagram
  actor User
  participant WebUI as Open WebUI
  participant Kong as AI Gateway Data Plane
  participant Id as Kong Identity
  participant OpenAI

  User->>WebUI: Prompt on sts-lab05-chat-jit using the same session
  WebUI->>Kong: POST /jit/v1/chat/completions, Bearer token
  Note over Kong: Same local JWT checks as scenario 1
  alt Cached principal
    Note over Kong: Reuse the cached principal
  else First lookup with no matching principal
    Kong->>Id: Lookup with the verified claims
    Id-->>Kong: Principal created
  else Existing principal not cached
    Kong->>Id: Lookup with the verified claims
    Id-->>Kong: Existing principal
  end
  Kong->>OpenAI: gpt-4o-mini with the vault credential
  OpenAI-->>Kong: Completion
  Kong-->>WebUI: Completion
  Note over Kong: Observability records the resolved principal
```

## Configuration and generated files

The lab reuses the existing AI Gateway and Data Plane. Scenario 2 uses Identity directory `default`. Step 7 creates that directory when the organization has none. Preview changes with `kongctl plan --mode apply`, review the saved plan, then apply it with `kongctl apply --plan`. Regenerate the plan after changing the YAML or retrying a partial apply. Do not use sync mode on the shared directory: it can remove managed resources that are not in the file. Wait for `STATE_IN_SYNC` before testing a route.

| Path | Contents |
|---|---|
| `config/02-provider.yaml` | Config Store, vault, and `sts-lab05-openai`. Step 4. |
| `config/03-auth-strategy.yaml` | `sts-lab05-entra-oidc`. Step 5. |
| `config/04-model.yaml` | `sts-lab05-chat` on `/v1`. Step 6. |
| `config/00-identity-directory.create.yaml` | Creates directory `default` when none exists. Step 7. |
| `config/00-identity-directory.yaml` | Fresh export of directory `default`. Generated in step 7. Not committed. |
| `config/05-identity-provider.yaml` | Trusted IdP `sts-lab05-entra-id`. Step 7. |
| `config/06-auth-strategy-jit.yaml` | `sts-lab05-entra-oidc-jit`. Step 8. |
| `config/07-model-jit.yaml` | `sts-lab05-chat-jit` on `/jit/v1`. Step 9. |
| `open-webui/docker-compose.linux.yml` | Open WebUI on native Linux. Step 3. |
| `open-webui/docker-compose.desktop.yml` | Open WebUI on Docker Desktop. Step 3. |
| `open-webui/certs/` | Lab certificate and key for HTTPS on port 3000. Step 3. |
| `plans/` | Local plan files. Not committed. |
| `artifacts/` | Saved `curl` bodies. Not committed. |
| `cleanup.sh` | Optional step 11. |

`LABS_DIR` is the `labs` directory. The shared `.env` is `$LABS_DIR/.env`.

## Outside this lab

This lab requires `ai.invoke` but does not differentiate access by group, role, or consumption profile. Per-principal quotas and limits are not configured. Step 11 lists what stays in place after the lab.

## References

- [OpenID Connect authentication with AI Gateway 2.0](https://developer.konghq.com/ai-gateway/openid-connect/)
- [OIDC attribution for AI cost management](https://developer.konghq.com/ai-cost-management/oidc-attribution/)
- [kongctl](https://github.com/Kong/kongctl)
