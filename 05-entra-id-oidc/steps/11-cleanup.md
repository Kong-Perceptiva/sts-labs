# Step 11. Cleanup (optional)

`cleanup.sh` removes the Lab 5 configuration in dependency order: models, auth strategies, provider and vault, then the OpenAI secret. It removes the Trusted IdP last, if its UUID is saved. The script reads `$LABS_DIR/.env`; keep the Konnect token, `AI_GATEWAY_ID`, `OPENAI_API_KEY`, tenant ID, and Kong client ID available so it can load the lab YAML and build the delete plans.

The script keeps the gateway, Data Plane, directory `default` (including its management metadata), the adopted YAML, and the shared `.env`. It also keeps the Config Store `sts-lab05-config-store`: `kongctl` does not delete a Config Store under an external AI Gateway. Other labs, other Trusted IdPs, JIT principals, Open WebUI, and Entra ID are outside the automatic cleanup.

## Preview and run cleanup

```bash
bash "$LABS_DIR/05-entra-id-oidc/cleanup.sh" --dry-run
```

The dry-run queries Konnect without deleting resources or local files. Review the `sts-lab05-` refs; the shared directory must not appear as a deletion.

- `nothing to delete`: the resources in that plan are already gone.
- `delete plan deferred`: a resource from an earlier step in the cleanup still blocks the plan. For example, a model still references an auth strategy, or Kong cannot rule out a vault reference in redacted credentials. A deferred line is not a verified delete plan. In the real run, the script removes the earlier resources and plans the deferred file again. An unrelated blocker stops the run.
- `no saved id`: the script will skip the Trusted IdP. See "Trusted IdP cleanup" below before proceeding if you also want to remove it.

```bash
bash "$LABS_DIR/05-entra-id-oidc/cleanup.sh"
```

On success the script removes this lab's `plans/`, `artifacts/`, and `out/`. If it stops partway through, fix the reported issue and rerun. Already deleted resources are skipped; a failed Trusted IdP deletion leaves `plans/` intact.

## Trusted IdP cleanup

The file `plans/sts-lab05-entra-id.id` saved in step 7, “Save the Trusted IdP UUID for cleanup,” identifies the exact IdP to delete. The script looks up that UUID in directory `default`, then checks the issuer and display name `Microsoft Entra ID` before deleting it. An issuer or display name alone does not establish that an IdP belongs to this lab.

If the file is missing and you can confirm the UUID of the IdP you created, restore it as the only line in that file and rerun the dry-run. If you cannot confirm the ID, leave the IdP in place. There is no need to remove it merely to rerun scenario 1.

If Konnect explicitly reports that associated principals block deletion, first decide whether those principals can be removed. Use the optional procedure below only for test principals you can identify.

## Optional: remove JIT test principals

The following query lists principals with an OIDC identity matching the issuer. A match does not prove the lab provisioned the principal. Compare the returned IDs with the test accounts confirmed in step 9; leave unrelated or unrecognized principals alone.

```bash
set -a
source "$LABS_DIR/.env"
set +a
export STS_LAB05_ENTRA_ISSUER="https://login.microsoftonline.com/${STS_LAB05_ENTRA_TENANT_ID}/v2.0"

kongctl get id trusted-idp principal \
  --directory-name default \
  --issuer-url "$STS_LAB05_ENTRA_ISSUER" \
  --page-size 100 \
  --output json
```

In the Konnect Identity UI, open directory `default` and remove one confirmed test principal at a time by matching its UUID. Do not select by display name or delete the directory. If this unblocks the IdP deletion, rerun `cleanup.sh`.

## Verify the result

With the shared `.env` loaded, each gateway query should return `[]`. The directory query should still print `default`.

```bash
set -a
source "$LABS_DIR/.env"
set +a

for resource in models auth-strategies model-providers vaults; do
  echo "$resource:"
  kongctl get ai-gateway "$resource" --gateway-id "$AI_GATEWAY_ID" --output json \
    | jq -c '[.[] | .name | select(startswith("sts-lab05-"))]'
done

kongctl get id directory default --output json | jq -r '.name'
```

If the Config Store exists, its secret list should no longer contain `sts-lab05-openai-auth-header`:

```bash
if config_store_id="$(kongctl get ai-gateway config-stores \
  --gateway-id "$AI_GATEWAY_ID" \
  --output json \
  | jq -er '.[] | select(.name == "sts-lab05-config-store") | .id')"; then
  kongctl get ai-gateway config-stores "$config_store_id" secrets \
    --gateway-id "$AI_GATEWAY_ID" \
    --output json \
    | jq -c '[.[] | .key | select(. == "sts-lab05-openai-auth-header")]'
fi
```

If cleanup reported that it deleted the Trusted IdP, replace `<idp-uuid>` below with the UUID from the delete log. Expect `not found`, not an authentication or network error. If cleanup skipped it, the IdP can still be present.

```bash
kongctl get id trusted-idp '<idp-uuid>' --directory-name default --output json
```

Any Lab 4 principals that were present before cleanup should still be listed:

```bash
kongctl get id principals --directory-name default --page-size 100 --output json \
  | jq -c '[.[] | .display_name | select(startswith("sts-lab04-"))]'
```

To repeat the lab, keep the same Entra registrations and Open WebUI configuration if they still work. Step 4 reuses the retained Config Store. In step 7, export the directory again without re-adopting it.

## Optional: Open WebUI and Entra ID

Set `COMPOSE_FILE` to the same file you used in step 3, "Choose a Compose file". Use `stop` to keep the containers or `down` to remove them. Both preserve the `open-webui` volume and chat history. The lab certificate in `open-webui/certs` stays in the repository.

```bash
docker compose --env-file "$LABS_DIR/.env" --file "$COMPOSE_FILE" down
```

To remove the Open WebUI data as well, run this separately:

```bash
docker compose --env-file "$LABS_DIR/.env" --file "$COMPOSE_FILE" down -v
```

In Entra ID, delete the **Open WebUI** and **Kong AI Gateway** app registrations only if they were created for this lab and are no longer used. This removes their app configuration, not the test accounts. Remove lab-only test accounts separately under **Identity > Users**, if desired.
