# Step 2. Microsoft Entra ID

Complete all Entra ID setup in this step, then save the four values Open WebUI and Kong need in `$LABS_DIR/.env`. No Konnect configuration changes here. After step 1, open the [Microsoft Entra admin center](https://entra.microsoft.com/) with permissions to register apps, grant admin consent, and create users.

If you are repeating the lab, verify and reuse its existing registrations and test users instead of creating duplicates. If the Open WebUI client secret expired, create a new one and update `.env`.

## Why two app registrations

Kong and Open WebUI have different roles in the authorization code flow.

| App registration | Role | What it has |
|---|---|---|
| Kong AI Gateway | Protected API | Application ID URI and the delegated scope `ai.invoke`. No redirect URI. No client secret. |
| Open WebUI | OAuth client | Redirect URI and a client secret. A delegated permission to call Kong. |

A delegated permission lets Open WebUI request an access token **on behalf of the signed-in user**. Kong checks that the token was issued for its API (`aud`) and that it carries the delegated scope `ai.invoke` (`scp`).

Kong validates the token with Entra ID's public keys. Kong does not use the Open WebUI client secret.

### Why is this secure

Kong does not trust Open WebUI to say who the user is. It accepts the call only when Entra ID has signed an access token for Kong's own application, with `ai.invoke`. The Open WebUI client secret is used only to complete that user's sign-in with Entra ID. It cannot, by itself, mint a token for Kong, and Kong never stores it. The OpenAI key stays in Kong and is not part of the user's token.

## Register Kong AI Gateway in Entra ID

1. Open **Identity > Applications > App registrations**.
2. Select **New registration**.

| Field | Value |
|---|---|
| Name | `Kong AI Gateway` |
| Supported account types | Accounts in this organizational directory only (single tenant) |
| Redirect URI | Leave empty |

3. Select **Register**. The **Overview** page stays open.
4. Copy **Application (client) ID** into `$LABS_DIR/.env` as `STS_LAB05_KONG_CLIENT_ID`.
5. On the same page, copy **Directory (tenant) ID** into `$LABS_DIR/.env` as `STS_LAB05_ENTRA_TENANT_ID`.

Those two names are already in `.env`, with empty values. Paste what is on this Overview before you leave it. Later steps read these lines. They do not ask the portal for them again.

### Expose an API

In the Kong AI Gateway app, open **Expose an API**. Set the Application ID URI first, then select **Add a scope**. Accept the suggested `api://<client-id>` URI if offered.

| Field | Value |
|---|---|
| Application ID URI | `api://<STS_LAB05_KONG_CLIENT_ID>` |
| Scope name | `ai.invoke` |
| Who can consent | Admins only |
| Admin consent display name | `Access Kong AI Gateway` |
| Admin consent description | `Allow users to invoke AI models through Kong AI Gateway` |
| State | Enabled |

The same client ID appears in three strings. They are not interchangeable.

| String | Where it is used |
|---|---|
| `api://<STS_LAB05_KONG_CLIENT_ID>` | Application ID URI. Enter it on this page. |
| `api://<STS_LAB05_KONG_CLIENT_ID>/ai.invoke` | Full scope. Open WebUI requests it at sign-in. The Compose files in step 3 already include it. Do not enter it here as a separate field. |
| `<STS_LAB05_KONG_CLIENT_ID>` | Audience. Step 5 requires this bare client ID in the token's `aud` claim. Kong does not accept the `api://` URI as the audience. |

Kong also requires `ai.invoke` in `scp`, not the full scope string. A valid token without that scope is rejected. That check is the authorization for this lab.

### Access token version

Stay in the Entra ID app registration named **Kong AI Gateway**. This edit is in Entra ID, not in Kong. Open **Manifest** in the left menu. That page is the registration as JSON. Inside the existing `api` object, set `requestedAccessTokenVersion` to the number `2`, then select **Save**. Change only that property. Replacing the whole `api` object removes the `ai.invoke` scope added above. If the property is missing or `null`, add it next to the other `api` fields:

```json
"requestedAccessTokenVersion": 2
```

Leaving it unset gives this single-tenant app v1 access tokens.

v2.0 access tokens use this issuer:

`https://login.microsoftonline.com/<tenant-id>/v2.0`

That string is `STS_LAB05_ENTRA_ISSUER`. Do not add it to `.env`. Each step builds it from `STS_LAB05_ENTRA_TENANT_ID`. v1 tokens use an issuer of the form `https://sts.windows.net/<tenant-id>/`, which would not match this lab. `ver` in a v2.0 token is `"2.0"`.

## Register Open WebUI

1. Go back to **Identity > Applications > App registrations**.
2. Select **New registration**.

| Field | Value |
|---|---|
| Name | `Open WebUI` |
| Supported account types | Accounts in this organizational directory only (single tenant) |
| Platform | Web |
| Redirect URI | `https://localhost:3000/oauth/microsoft/callback` |

Open WebUI in this lab is served with HTTPS on port 3000, including when the browser is on the same machine. The certificate and key are already in `open-webui/certs`. Step 3 does not ask you to generate them.

Use `https://localhost:3000/oauth/microsoft/callback` when the browser opens Open WebUI on that same machine. `localhost` is that machine from the browser.

A private IP is a different host. Entra ID rejects an `http` redirect on a private IP, so that callback is `https://<private-ip>:3000/oauth/microsoft/callback`. After sign-in, Entra ID sends the browser to this URL with the authorization code.

The path `/oauth/microsoft/callback` stays the same. Leave `STS_LAB05_OPENWEBUI_PUBLIC_ORIGIN` unset to use `https://localhost:3000`. If the browser uses a private IP, set that variable in `$LABS_DIR/.env` to `https://<private-ip>:3000` with no trailing slash before step 3. The Compose files set `WEBUI_URL` and `MICROSOFT_REDIRECT_URI` from it, and the proxy issues a certificate for that address with the key already in the lab. Register the same callback here. Entra ID rejects the sign-in when they differ.

3. Select **Register**. The **Overview** page stays open.
4. Copy **Application (client) ID** into `$LABS_DIR/.env` as `STS_LAB05_OPENWEBUI_CLIENT_ID`. That name is already in the file and starts empty.

The redirect URI for this lab is HTTPS. Do not enable implicit grant, and do not enable public client flows. This client is a confidential web client with a secret.

### Create the client secret

In the Open WebUI app registration, open **Certificates & secrets > Client secrets > New client secret**. Add a description such as `lab-05` and choose an expiry you can finish the lab within.

Copy the **Value** column immediately into `$LABS_DIR/.env` as `STS_LAB05_OPENWEBUI_CLIENT_SECRET`. The **Secret ID** is not the secret. The portal shows the Value only once, so paste it before you close the page.

Only Open WebUI sends this secret, and only to Entra ID, when it exchanges the authorization code and when it refreshes the token. Kong never receives it.

### Grant the delegated permission

In the Open WebUI app registration:

1. Open **API permissions**.
2. Select **Add a permission**.
3. Open the tab where Kong AI Gateway is listed. It may be absent from **My APIs** and present under **APIs my organization uses**. Search for `Kong AI Gateway` if the list is long.
4. Choose **Delegated permissions**.
5. Select `ai.invoke`.
6. Select **Add permissions**.
7. Select **Grant admin consent for** the tenant, and confirm.

The Kong AI Gateway permission row must show **Granted** and a green status. Application permissions are the wrong type. This lab uses a delegated scope so the token represents the user.

Admin consent grants Open WebUI the delegated permission tenant-wide, subject to sign-in and assignment policies. Signing in authenticates the user; it does not ask them to grant that permission again.

## Create and assign two test users

These users live in Entra ID. They do not need an on-premises Active Directory.

1. Open **Identity > Users > All users**.
2. Select **New user > Create new user**.
3. Set a user principal name in the tenant domain, a display name, and a temporary password. Finish the wizard.
4. Repeat for a second user.

Sign in once with each test account to complete any required password change. Scenario 2 uses the two accounts to demonstrate separate principals.

### Allow those users into Open WebUI

An app registration is the application's definition. The enterprise application is the service principal in this tenant, which is what user assignment attaches to.

1. Open **Identity > Applications > Enterprise applications**.
2. Open **Open WebUI**.
3. Open **Properties**. Set **Enabled for users to sign-in** to **Yes**. Set **Assignment required** to **Yes**. Save.
4. Open **Users and groups > Add user/group**. Assign both test users. Select **Assign**.

With assignment required, a user who is not assigned cannot complete Open WebUI login.

Leave assignment requirement off for the Kong AI Gateway enterprise application in this lab. The Open WebUI assignments govern sign-in. Kong authorizes the chat request using the access token. Step 11 adds the app roles that later appear in that token.

## Save and verify the lab values

`$LABS_DIR/.env` should already contain the four values pasted from the portal pages above. Confirm the lines, save the file, and do not commit it. If one is still empty, go back to that app's **Overview** or **Certificates & secrets** and copy it now. The client secret Value cannot be displayed again. Create a new secret if that page was closed before the value was saved.

```bash
STS_LAB05_ENTRA_TENANT_ID=
STS_LAB05_KONG_CLIENT_ID=
STS_LAB05_OPENWEBUI_CLIENT_ID=
STS_LAB05_OPENWEBUI_CLIENT_SECRET=
```

| Variable | Paste this value |
|---|---|
| `STS_LAB05_ENTRA_TENANT_ID` | Directory (tenant) ID from the Kong AI Gateway app |
| `STS_LAB05_KONG_CLIENT_ID` | Application (client) ID from the Kong AI Gateway app |
| `STS_LAB05_OPENWEBUI_CLIENT_ID` | Application (client) ID from the Open WebUI app |
| `STS_LAB05_OPENWEBUI_CLIENT_SECRET` | Client secret **Value** from the Open WebUI app |

Save the file before running the check. The check only reads `.env`. It prints lengths, not the values. A length of 0 means that line is still empty.

```bash
set -a
source "$LABS_DIR/.env"
set +a

export STS_LAB05_ENTRA_ISSUER="https://login.microsoftonline.com/${STS_LAB05_ENTRA_TENANT_ID}/v2.0"

echo "tenant id length: ${#STS_LAB05_ENTRA_TENANT_ID}"
echo "kong client id length: ${#STS_LAB05_KONG_CLIENT_ID}"
echo "open webui client id length: ${#STS_LAB05_OPENWEBUI_CLIENT_ID}"
echo "open webui client secret length: ${#STS_LAB05_OPENWEBUI_CLIENT_SECRET}"
echo "issuer: $STS_LAB05_ENTRA_ISSUER"
```

A GUID length is 36. A secret length of 0 means the Value was not saved. The issuer must end in `/v2.0`.

Keep `STS_LAB05_ENTRA_ISSUER` derived from the tenant ID; it does not need its own `.env` entry. Before continuing, confirm the delegated permission shows **Granted** and both test users are assigned to the Open WebUI enterprise application.

## Access token and ID token

Kong must receive the **access token**. The ID token is for Open WebUI. Its `aud` is the Open WebUI client ID, and it does not carry `scp: ai.invoke`. Sending the ID token to Kong fails audience or scope validation.

This is an anonymized v2.0 access-token payload. The identifiers are placeholders. In the example, `aud` is the Kong client ID and `azp` is the Open WebUI client ID. Those two GUIDs are not interchangeable.

```json
{
  "iss": "https://login.microsoftonline.com/00000000-0000-0000-0000-000000000002/v2.0",
  "aud": "00000000-0000-0000-0000-000000000001",
  "sub": "pairwise-subject-for-this-client",
  "oid": "00000000-0000-0000-0000-000000000003",
  "tid": "00000000-0000-0000-0000-000000000002",
  "azp": "00000000-0000-0000-0000-000000000004",
  "scp": "ai.invoke",
  "name": "Example User",
  "email": "user@example.com",
  "exp": 1893456000,
  "ver": "2.0"
}
```

| Claim | Role in this lab |
|---|---|
| `iss` | Required. Must equal `STS_LAB05_ENTRA_ISSUER`. |
| `aud` | Required. The resource the token is for: the Kong AI Gateway application client ID, not the Application ID URI and not the Open WebUI client ID. |
| `azp` | Present. The client that requested the token: the Open WebUI application client ID. Kong does not use it as the audience. |
| `scp` | Required. Delegated scopes, including `ai.invoke`. This is the scope authorization check. |
| `exp` | Required. Kong rejects an expired token. |
| `ver` | `"2.0"`. Kong matches the v2.0 issuer rather than reading `ver` as a separate setting. |
| `sub` | Pairwise subject scoped to the application. Do not assume it matches across applications or equals the directory object ID. This is the Trusted IdP's default principal identifier. |
| `oid` | The user's immutable object ID in the tenant directory. Stable across applications in that tenant. This lab does not map it. |
| `tid` | The tenant ID, the same directory as `STS_LAB05_ENTRA_TENANT_ID`. Kong does not require it beyond the issuer. |
| `name`, `email` | Optional. They depend on what Entra ID puts in the access token. Step 7 maps them onto the principal when they are present. |
| `roles` | Added in step 11, after the app roles are assigned. It is absent from the tokens used in steps 6 and 9. |

Signature is not a payload claim. Kong fetches the signing keys from the issuer's discovery document. `ssl_verify: true` checks that TLS connection.

You do not need to paste a real token into the lab. Open WebUI attaches the access token when the connection authentication is OAuth.

## References

- [Entra ID application registrations](https://learn.microsoft.com/en-us/entra/identity-platform/quickstart-register-app)
- [Expose an API and delegated scopes](https://learn.microsoft.com/en-us/entra/identity-platform/quickstart-configure-app-expose-web-apis)
- [Access token claims](https://learn.microsoft.com/en-us/entra/identity-platform/access-token-claims-reference)
- [Access tokens and the v2.0 issuer](https://learn.microsoft.com/en-us/entra/identity-platform/access-tokens)
- [Add app roles and receive them in tokens](https://learn.microsoft.com/en-us/entra/identity-platform/howto-add-app-roles-in-apps)
