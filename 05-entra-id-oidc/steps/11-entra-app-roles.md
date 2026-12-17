# Step 11. Create and assign the app roles

The principals from step 9 do not have roles yet. Entra ID adds a `roles` claim only after you create app roles on the API that receives the token and assign those roles to the test users. This step changes Entra ID only. It does not change the Trusted IdP.

Create the roles on the **Kong AI Gateway** app registration. A role created on the Open WebUI registration is not included in the access token issued for Kong.

The values `ai.standard` and `ai.premium` are the strings Kong matches in later steps. An app role keeps that same value in another tenant. A security group's object ID does not: that UUID belongs to one directory. A company tenant can assign these roles to groups, which depends on that tenant's licensing. This lab assigns each role directly to one test user.

## Create the app roles

1. Open the [Microsoft Entra admin center](https://entra.microsoft.com/).
2. Go to **Identity > Applications > App registrations**.
3. Open **Kong AI Gateway**. Do not open **Open WebUI**.
4. Select **App roles**.
5. Select **Create app role** and enter the Standard row. Select **Apply**.
6. Select **Create app role** again and enter the Premium row. Select **Apply**.

| Field | Standard | Premium |
|---|---|---|
| Display name | AI Standard | AI Premium |
| Allowed member types | Users/Groups | Users/Groups |
| Value | `ai.standard` | `ai.premium` |
| Description | Standard AI consumption tier | Premium AI consumption tier |
| Do you want to enable this app role? | Yes | Yes |

Both roles should now appear in the App roles list as enabled.

## Assign one role to each test user

1. Go to **Identity > Applications > Enterprise applications**.
2. Open **Kong AI Gateway**. This is the enterprise application for the registration above, not the Open WebUI enterprise application.
3. Select **Users and groups**.
4. Select **Add user/group**.
5. Under **Users**, select User 1.
6. Under **Select a role**, select **AI Premium**.
7. Select **Assign**.
8. Repeat **Add user/group** for User 2 and select **AI Standard**.

| Test user | App role | Value in the access token |
|---|---|---|
| User 1 | AI Premium | `ai.premium` |
| User 2 | AI Standard | `ai.standard` |

Leave both users assigned to the Open WebUI enterprise application. That assignment controls who can sign in to Open WebUI. The assignment in this step controls the `roles` claim in the access token issued for Kong.

`roles` is an array even when the user has one app role. User 1's token contains `"roles": ["ai.premium"]`. User 2's token contains `"roles": ["ai.standard"]`.

Leave **Assignment required** unchanged on the Kong AI Gateway enterprise application. Do not change `ai.invoke`, the v2.0 issuer, the audience, or the OAuth settings from step 2.

## Refresh each user's token and principal

The sessions from step 9 still hold access tokens issued before the roles were assigned. Sign in again to obtain a new access token that can carry the updated `roles` claim. A fresh token does not invalidate the principal cached by the Kong Data Plane. Kong can update the principal on the first request after that cache expires.

For each test user:

1. Sign out of Open WebUI.
2. Sign in again as that user.
3. Select `sts-lab05-chat-jit` and send a short prompt, such as `Reply with one word: OK`.

The new sign-in requests a fresh token. The prompt gives Kong a request that can refresh the principal. A prompt sent during the old session does not add the role.

If the checks below do not show the role, read the directory cache lifetime and wait for it to pass:

```bash
kongctl get identity directories \
  --output json | jq '.[] | select(.name == "default") | {name, ttl_secs}'
```

The default is 600 seconds (10 minutes). This is Kong's cache TTL, not an Entra ID propagation deadline. After the cache expires, sign out, sign in, and send the prompt again. If the role is still missing, verify the assignment on the Kong AI Gateway enterprise application. Leave the directory TTL unchanged, and do not delete the principal or restart the Data Plane. You do not need to copy the access token out of the browser.

## Check metadata and group membership

Run the principal query once for each test user. Replace `<NAME>` with the principal's exact `display_name` from step 9. Step 7 maps this field from the access token's `name` claim. Do not use the email address or the Entra object ID.

```bash
kongctl get identity principals \
  --directory-name default \
  --display-name "<NAME>" \
  --output json
```

User 1, assigned AI Premium, has this metadata. User 2 has `"roles": ["ai.standard"]`. `Test User` is an example `display_name`.

```json
{
  "display_name": "Test User",
  "type": "user",
  "metadata": {
    "roles": [
      "ai.premium"
    ]
  },
  "provisioned_by": "trusted_idp",
  "active": true
}
```

The same requests create the groups. Both `ai.premium` and `ai.standard` have `provisioned_by: trusted_idp`.

```bash
kongctl get identity groups \
  --directory-name default \
  --output json
```

This command prints the membership of each group:

```bash
for group in ai.premium ai.standard; do
  echo "=== $group ==="
  kongctl get identity group membership \
    --directory-name default \
    --group-name "$group" \
    --output json
done
```

| Group | Member |
|---|---|
| `ai.premium` | User 1 |
| `ai.standard` | User 2 |

The membership output shows the principal's `display_name` in the member's `name` field.

Continue to [step 12](12-corporate-roles-and-groups.md).

## References

- [Add app roles and receive them in tokens](https://learn.microsoft.com/en-us/entra/identity-platform/howto-add-app-roles-in-apps)
