# Step 15. Cleanup (optional)

Skip this step if you want to keep the lab running. `cleanup.sh` removes the Lab 5 gateway resources, including the tiered model before its policy. It removes the Trusted IdP last, if its UUID was saved in step 7.

After deleting the provider and vault, the script deletes only `sts-lab05-openai-auth-header` from `sts-lab05-config-store`. It does not delete the Config Store: `kongctl` 1.28.1 leaves stores under an external gateway out of declarative delete plans. Step 4 reuses the store on the next run.

The script keeps the shared gateway, Data Plane, directory `default`, and `.env`. It does not remove other labs' resources, other Trusted IdPs, JIT principals, groups or memberships, Open WebUI data, or Entra ID resources.

## Preview and run cleanup

Keep the values used to apply the lab in `$LABS_DIR/.env` so `kongctl` can load the manifests.

```bash
bash "$LABS_DIR/05-entra-id-oidc/cleanup.sh" --dry-run
```

Review the `sts-lab05-` refs. The Config Store, the directory, and the `ai.premium` and `ai.standard` groups should not appear as deletions.

- `nothing to delete`: the resources in that plan are already gone.
- `delete plan deferred`: an earlier resource still blocks the plan, such as the tiered model referencing its policy. The real run deletes the blocker and generates the plan again. An unrelated blocker stops the script.
- `no saved id`: the script skips the Trusted IdP. See [Trusted IdP cleanup](#trusted-idp-cleanup) if you also want to remove it.

```bash
bash "$LABS_DIR/05-entra-id-oidc/cleanup.sh"
```

On success the script removes this lab's `plans/`, `artifacts/`, and `out/`. If cleanup fails, resolve the reported issue and rerun. It skips resources that are already gone and keeps the local files until cleanup succeeds.

## Verify the result

Each gateway query should return `[]`. The directory query should still print `default`.

```bash
set -a
source "$LABS_DIR/.env"
set +a

for resource in models auth-strategies policies model-providers vaults; do
  echo "$resource:"
  kongctl get ai-gateway "$resource" --gateway-id "$AI_GATEWAY_ID" --output json \
    | jq -c '[.[] | .name | select(startswith("sts-lab05-"))]'
done

kongctl get id directory default --output json | jq -r '.name'
```

If the Config Store exists, its secret list should not contain `sts-lab05-openai-auth-header`. Expect `[]`:

```bash
config_store_id="$(kongctl get ai-gateway config-stores \
  --gateway-id "$AI_GATEWAY_ID" \
  --output json \
  | jq -r '.[] | select(.name == "sts-lab05-config-store") | .id')" &&
if [[ -n "$config_store_id" ]]; then
  kongctl get ai-gateway config-stores "$config_store_id" secrets \
    --gateway-id "$AI_GATEWAY_ID" \
    --output json \
    | jq -c '[.[] | .key | select(. == "sts-lab05-openai-auth-header")]'
fi
```

If cleanup deleted the Trusted IdP, use its UUID from the cleanup output. Expect `not found`. If cleanup skipped it, the IdP can still be present.

```bash
kongctl get id trusted-idp '<idp-uuid>' --directory-name default --output json
```

## Trusted IdP cleanup

The script uses the UUID saved in `plans/sts-lab05-entra-id.id` in [step 7](07-trusted-identity-provider.md#save-the-trusted-idp-uuid-for-cleanup). It checks that this IdP is in directory `default` and matches the issuer and display name. If the file is missing, restore it only if you can confirm the exact UUID of the lab's IdP; otherwise, leave the IdP in place.

If Konnect reports that associated principals block deletion, you can leave the IdP in place. If you need to remove it, use the principal IDs recorded in step 9 to identify the test accounts in Konnect. Remove only confirmed lab principals that are no longer in use, then rerun the script. Leave `ai.premium` and `ai.standard` in place; other users can share those groups.

## Optional: Open WebUI and Entra ID

To take Open WebUI offline, set `COMPOSE_FILE` to the same file you used in [step 3](03-open-webui-setup.md#choose-a-compose-file) and stop the containers. This preserves chat history and the `open-webui` volume.

```bash
docker compose --env-file "$LABS_DIR/.env" --file "$COMPOSE_FILE" stop
```

To retire the lab roles, remove the test assignments under **Enterprise applications > Kong AI Gateway > Users and groups**. If **AI Standard** and **AI Premium** were created for this lab and are no longer used, disable them under **App registrations > Kong AI Gateway > App roles**, then delete them. Keep the app registrations, test users, and Open WebUI sign-in assignments.

If you repeat the rate limit tests, follow [step 11](11-entra-app-roles.md#assign-one-role-to-each-test-user) to restore the baseline: User 1 gets **AI Premium**, and User 2 gets **AI Standard**.
