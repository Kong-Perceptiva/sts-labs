# Lab 5. Corporate SSO and per-user AI attribution

Use Microsoft Entra ID to sign in to Open WebUI and call a model through Kong AI Gateway. Users do not need individual API keys or AI Consumer records. Kong keeps the upstream OpenAI key separate from the user's access token.

Two scenarios stay active together:

1. **Corporate SSO (`/v1`).** Kong validates the Entra ID access token and requires `ai.invoke`. Konnect records the request without a principal.
2. **SSO with Just-in-Time provisioning (`/jit/v1`).** Kong performs the same token checks and resolves a Kong Identity principal. The first call creates the principal if it does not exist, so Konnect can attribute requests to each user.

The scenarios run side by side. They reuse the existing gateway and Data Plane. Scenario 2 uses Identity directory `default`. Step 7 creates it when the organization has none, and adopts it only when an existing directory is unmanaged. Adoption changes management metadata without recreating the directory or its principals.

## Start

Complete the [shared lab setup](../README.md) first. Use the existing `$LABS_DIR/.env`; step 2 adds the Entra ID values.

| Step | File | What it does |
|---|---|---|
| 0 | `steps/00-lab-intro.md` | Architecture, the two scenarios, and the file map. |
| 1 | `steps/01-prerequisites.md` | Sets `LABS_DIR`. Checks `kongctl` 1.28.1, `jq`, and Docker. |
| 2 | `steps/02-entra-id-configuration.md` | Both Entra ID app registrations, the scope, the users, and the values to copy. |
| 3 | `steps/03-open-webui-setup.md` | Open WebUI on native Linux or Docker Desktop, then Microsoft login. |
| 4 | `steps/04-provider-setup.md` | Config Store, vault, and provider `sts-lab05-openai`. |
| 5 | `steps/05-oidc-auth-strategy.md` | Auth strategy `sts-lab05-entra-oidc`, without principal resolution. |
| 6 | `steps/06-oidc-model-and-testing.md` | Model `sts-lab05-chat`, negative `curl` checks, and the first Open WebUI connection. |
| 7 | `steps/07-trusted-identity-provider.md` | Prepares directory `default` and creates the Trusted IdP. |
| 8 | `steps/08-oidc-jit-auth-strategy.md` | Auth strategy `sts-lab05-entra-oidc-jit`. |
| 9 | `steps/09-jit-model-and-testing.md` | Model `sts-lab05-chat-jit`, the second connection, and a second user. |
| 10 | `steps/10-observability-and-user-attribution.md` | Compares the two models in Konnect Observability. |
| 11 | `steps/11-cleanup.md` | Optional. Deletes Lab 5 resources. The directory and Lab 4 principals stay. |

