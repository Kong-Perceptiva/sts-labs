# Step 12. Role mapping and group membership

This step does not change Kong configuration. The Trusted IdP configured in step 7 already maps the `roles` claim from the Microsoft Entra ID access token.

Two entries in the mapping use the same claim for different purposes:

| Mapping | Purpose |
|---|---|
| `groups: roles` | Automatically provisions Kong Identity Groups and synchronizes principal membership. |
| `metadata.roles: roles` | Stores the role array as principal metadata for dynamic policy evaluation. |

Both mappings use Microsoft Entra ID as the source of truth for user roles.

Group mapping provides visibility and membership management in AI Access Management. Metadata mapping provides the attributes used by the rate limiting policy in step 13.

## Kong Identity Groups vs AI Consumer Groups

The groups created by this mapping are Kong Identity Groups in directory `default`. Their members are principals, not AI Consumers.

When JIT provisioning resolves and refreshes a principal:

- Groups are created automatically when they do not exist.
- The principal is added to groups matching the current roles.
- Previous mapped memberships are removed when the corresponding roles are no longer present.

In this lab, groups contain users directly. No nested group structure is used.

AI Consumer Groups are separate AI Gateway entities that support group-scoped policies. Kong Identity principals can also be associated with AI Consumer Groups through the reserved `consumer_groups` metadata field, but this compatibility mechanism is not used in this lab.

## Policy support

| Policy or mechanism | Behavior |
|---|---|
| Rate Limiting Advanced | Supports individual principal counters and dynamic limits through CEL expressions. |
| AI Rate Limiting Advanced | Does not currently support direct attachment to Kong Identity Groups or dynamic configuration through `expressions`. Alternative identity-based quota mechanisms exist but are outside the scope of this lab. |
| Policy conditions and CEL ACL | Can evaluate group membership through `principal.groups` on AI Gateway 2.3. This does not attach a policy directly to the group. |

This lab deliberately maintains both mappings. Groups provide membership visibility and support other group-based governance capabilities, while metadata provides a simple way to evaluate corporate roles without referencing internal group IDs.

Step 13 uses a single Rate Limiting Advanced policy to select the request limit from `principal.metadata.roles`, with an independent counter for each principal.

Users with the same role receive the same limit, but they do not share a rate limit counter.

[Step 11](11-entra-app-roles.md#check-metadata-and-group-membership) already checks the metadata and the membership. The same membership can also be inspected in Konnect under AI Access Management. Continue to [step 13](13-tiered-rate-limit-policy.md).

## References

- [Access management concepts](https://developer.konghq.com/ai-access-management/concepts/)
- [Kong Identity principals](https://developer.konghq.com/identity/principals/)
- [Kong Identity directories](https://developer.konghq.com/identity/directories/)
- [AI Consumer Groups](https://developer.konghq.com/ai-gateway/entities/ai-consumer-group/)
- [Consumer-to-user migration, known issues](https://developer.konghq.com/ai-gateway/consumer-to-user-migration/#known-issues)
- [Configure dynamic Policy config with CEL](https://developer.konghq.com/ai-gateway/configure-dynamic-plugin-config-with-cel/)
- [AI Rate Limiting Advanced policy](https://developer.konghq.com/ai-gateway/policies/ai-rate-limiting-advanced/)