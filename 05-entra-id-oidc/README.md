# Lab 5. Corporate SSO, per-user attribution, and role-based limits

Use Microsoft Entra ID to sign in to Open WebUI and call a model through Kong AI Gateway. Users do not need individual API keys or AI Consumer records. Kong keeps the upstream OpenAI key separate from the user's access token.

Three scenarios stay active together:

1. **Corporate SSO (`/v1`).** Kong validates the Entra ID access token and requires `ai.invoke`. Konnect records the request without a principal.
2. **SSO with Just-in-Time provisioning (`/jit/v1`).** Kong performs the same token checks and resolves a Kong Identity principal. The first call creates the principal if it does not exist, so Konnect can attribute requests to each user.
3. **Role-based rate limiting (`/tiered/v1`).** Kong uses the same sign-in and the same JIT principal. A Rate Limiting Advanced policy reads the Entra ID app role on that principal and applies that person's request limit. Each principal has its own counter.

Scenario 3 reuses the provider, the Trusted Identity Provider, and the JIT auth strategy. It does not replace the first two models. The Trusted IdP created in step 7 already copies the `roles` claim into principal metadata and Kong Identity groups, so scenarios 2 and 3 resolve the same role information. Only scenario 3 attaches the rate limit policy.

The scenarios run side by side. They reuse the existing gateway and Data Plane. Scenario 2 uses Identity directory `default`. Step 7 creates it when the organization has none, and adopts it only when an existing directory is unmanaged. Adoption changes management metadata without recreating the directory or its principals. Scenario 3 does not adopt the directory again and does not change its settings.

## Start

Complete the [shared lab setup](../README.md) first. Use the existing `$LABS_DIR/.env`; step 2 adds the Entra ID values.

| Step | File | What it does |
|---|---|---|
| 0 | `steps/00-lab-intro.md` | Architecture, the three scenarios, and the file map. |
| 1 | `steps/01-prerequisites.md` | Sets `LABS_DIR`. Checks `kongctl` 1.28.1, `jq`, and Docker. |
| 2 | `steps/02-entra-id-configuration.md` | Both Entra ID app registrations, the scope, the users, and the values to copy. |
| 3 | `steps/03-open-webui-setup.md` | Open WebUI on native Linux or Docker Desktop, then Microsoft login. |
| 4 | `steps/04-provider-setup.md` | Config Store, vault, and provider `sts-lab05-openai`. |
| 5 | `steps/05-oidc-auth-strategy.md` | Auth strategy `sts-lab05-entra-oidc`, without principal resolution. |
| 6 | `steps/06-oidc-model-and-testing.md` | Model `sts-lab05-chat`, negative `curl` checks, and the first Open WebUI connection. |
| 7 | `steps/07-trusted-identity-provider.md` | Prepares directory `default` and creates the Trusted IdP. |
| 8 | `steps/08-oidc-jit-auth-strategy.md` | Auth strategy `sts-lab05-entra-oidc-jit`. |
| 9 | `steps/09-jit-model-and-testing.md` | Model `sts-lab05-chat-jit`, the second connection, and a second user. |
| 10 | `steps/10-observability-and-user-attribution.md` | Compares the models in Konnect Observability. |
| 11 | `steps/11-entra-app-roles.md` | Creates the Entra ID app roles and assigns one to each test user. |
| 12 | `steps/12-corporate-roles-and-groups.md` | Explains the Kong Identity groups created from app roles, and the plugin limits that keep them separate from AI Consumer Groups. |
| 13 | `steps/13-tiered-rate-limit-policy.md` | Policy `sts-lab05-tiered-rate-limit`. |
| 14 | `steps/14-tiered-model-and-testing.md` | Model `sts-lab05-chat-tiered`, the third connection, the limit tests, and a role change in Entra ID. |
| 15 | `steps/15-cleanup.md` | Optional. Deletes Lab 5 resources. The directory, groups, and Lab 4 principals stay. |
