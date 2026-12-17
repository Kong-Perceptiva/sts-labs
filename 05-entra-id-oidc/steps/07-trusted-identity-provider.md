# Step 7. Trusted Identity Provider

Prepare directory `default` and register Microsoft Entra ID as a Trusted Identity Provider (IdP) for scenario 2. This does not change scenario 1. Complete step 6 first and check the scenario 2 runtime requirement in step 1, “Commands to verify configuration.”

A **Kong Identity directory** is a regional collection in Konnect. It stores principals (users, apps, or workloads), their identities and credentials. It also controls which control planes can use the directory. It is separate from Entra ID; the lab does not copy Entra users into Kong.

The **Trusted IdP** links a verified Entra access token to a principal using `sub`, not `oid`. Step 9 triggers just-in-time (JIT) provisioning when an authenticated request has no matching principal. Registering the IdP does not create principals.

## Check the directory and choose one case

Use the same shell throughout this step. The list comes from the Konnect organization and region configured in `kongctl`. A new organization can have no directory. Creating the first principal in the Konnect UI can create `default`, so Lab 4 may already have created it.

```bash
set -a
source "$LABS_DIR/.env"
set +a

cd "$LABS_DIR/05-entra-id-oidc"
mkdir -p plans
export STS_LAB05_ENTRA_ISSUER="https://login.microsoftonline.com/${STS_LAB05_ENTRA_TENANT_ID}/v2.0"

kongctl get id directory --output json | jq 'map({name, id, managed_by})'
```

Use external `jq` because `kongctl` 1.28.1 can ignore its own `--jq` flag for Identity reads. The name `default` does not mean `kongctl` manages it. `"managed_by": {}` means the directory exists in Konnect but has not been adopted. Adoption adds management metadata without recreating the directory or changing its principals or API keys. `kongctl` needs a managed parent to plan the IdP; `!lookup` only gives read access.

- **Case 1 — `[]`:** No directory exists. Create `default`.
- **Case 2 — `default` with `"managed_by": {}`:** Adopt the directory.
- **Case 3 — `default` with `"kongctl-namespace": "default"`:** It is already managed. Go straight to **Export the managed directory**.

All three cases use a fresh export before planning the IdP.

**Stop** if the listing fails or shows no output, if `default` has different ownership metadata, or if there is another directory but no `default`. Check the organization and region. Konnect allows one directory per region by default; do not create a second directory or rename an existing one.

### Case 1 — Create the directory

Use the creation manifest, not an export from an earlier run. It creates a managed `default` that the organization's control planes can use, without creating principals.

```bash
kongctl plan --mode apply -f config/00-identity-directory.create.yaml \
  --output-file plans/directory.create.apply-plan.json &&
jq '.changes' plans/directory.create.apply-plan.json
```

If the new plan has only one `CREATE` for `identity_directory` (ref `sts-lab05-directory`, name `default`), apply it:

```bash
kongctl apply --plan plans/directory.create.apply-plan.json --auto-approve --output json
```

After it succeeds, continue at **Export the managed directory**.

### Case 2 — Adopt the directory

```bash
kongctl adopt identity directory default --namespace default --dry-run --output json
```

Expect `"dry_run": true` and one `identity_directory` change for the listed `id`: `metadata_location` is `managed_by`, `before` is `{}`, and `after` sets `kongctl-namespace` to `default`, `kongctl-protected` to `"false"`, `tool` to `kongctl`, and `version` to `1.28.1`.

The dry-run does not adopt anything. If it shows only that change, run the real adoption:

```bash
kongctl adopt identity directory default --namespace default --output json
```

Confirm the output shows `resource_type: identity_directory`, the same directory `id`, and both `name` and `namespace` set to `default`. Then continue at **Export the managed directory**.

If the adoption command says the directory is already managed:

```text
Error: directory "default" already has namespace "default"; use --overwrite-namespace to adopt it
```

Do not pass `--overwrite-namespace`. Refresh the listing. If the namespace is `default`, follow case 3.

### Case 3 — The directory is already managed

Skip creation and adoption. Continue at **Export the managed directory**.

## Export the managed directory

Always export `default` from Konnect. Export only the directory, without `--include-child-resources`, so no existing principals, API keys, or other IdPs enter the plan.

```bash
kongctl dump declarative --resources=identity.directories --filter-name=default \
  --output-file plans/directory.export.yaml &&
mv plans/directory.export.yaml config/00-identity-directory.yaml
```

The new export replaces the local, gitignored file only if the dump succeeds. Keep its settings unchanged. The `.example.yaml` is only a format example. Continue at **Preview the Trusted IdP**.

## Preview the Trusted IdP

Run this block after exporting. It fills in the IdP template and previews the plan only if the export matches the live directory managed in namespace `default`.

```bash
dir_id="$(kongctl get id directory default --output json |
  jq -r 'select(.managed_by["kongctl-namespace"] == "default") | .id // empty')"
dir_ref="$(awk '$1 == "ref:" || $2 == "ref:" {print $NF; exit}' config/00-identity-directory.yaml)"

if [[ -n "$dir_id" && "$dir_ref" == "$dir_id" ]]; then
  echo "OK: directory ref is $dir_ref"
  sed "s/__DIRECTORY_REF__/${dir_ref}/" config/05-identity-provider.yaml \
    > plans/identity-provider.rendered.yaml &&
  kongctl plan --mode apply -f config/00-identity-directory.yaml \
    -f plans/identity-provider.rendered.yaml \
    --output-file plans/identity-provider.apply-plan.json &&
  jq '.changes // []' plans/identity-provider.apply-plan.json
else
  echo "No plan: the export does not match a directory managed in namespace default." >&2
fi
```

Expect one `CREATE` for `identity_trusted_idp` with ref `sts-lab05-entra-id` and the live directory UUID in `parent.id`. If the plan shows `[]`, skip apply, but still verify the IdP and save its UUID. The mapping includes `name`, `email`, and `roles`. Step 12 explains the `roles` entries. Step 11 is where those roles are assigned in Entra ID. Do not apply a previous plan after a failure or a plan that changes the directory, principals, or other IdPs.

If you see `No plan` or `directory "default" is not owned by kongctl`, refresh the directory listing and follow the matching case before exporting again. A successful dry-run alone leaves the directory unmanaged.

The deferred `!env` warning is expected: the plan stores `__ENV__:STS_LAB05_ENTRA_ISSUER` and reads the real v2.0 issuer at apply time:

```text
Warning: Contains deferred !env values. Execution resolves them from the current environment, so executed values may differ from the plan.
```

## Apply the Trusted IdP

Apply only the plan you just reviewed, in the same shell with `STS_LAB05_ENTRA_ISSUER` still exported.

```bash
kongctl apply --plan plans/identity-provider.apply-plan.json --auto-approve --output json
```

## Commands to verify configuration

```bash
idp_json="$(kongctl get id trusted-idp --directory-name default \
  --issuer-url "$STS_LAB05_ENTRA_ISSUER" --output json)" &&
jq . <<<"$idp_json"
```

In directory `default`, expect the display name `Microsoft Entra ID`, the v2.0 issuer from step 2, `jit_provisioning_enabled: true`, and `vault_access_enabled: false` (no Token Vault sign-in). The mapping sends `name` to `display_name`, `email` to `email`, and `roles` to both `groups` and `metadata.roles`. Without `name`, the display name can fall back to `sub`; without `email`, the email identity stays unset. Step 12 explains the two `roles` entries. This IdP is not updated again.

## Save the Trusted IdP UUID for cleanup

After verifying the Lab 05 IdP, run this block in the same shell before moving on to step 8. It saves the UUID in `plans/sts-lab05-entra-id.id` without changing Konnect. Step 15 uses that file to identify the exact IdP to delete. Without it, automatic cleanup skips the IdP.

```bash
idp_id="$(jq -r '.id // empty' <<<"${idp_json:-}")"
if [[ "$idp_id" =~ ^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$ ]]; then
  printf '%s\n' "$idp_id" > plans/sts-lab05-entra-id.id &&
  echo "OK: saved Trusted IdP id"
else
  echo "No valid Trusted IdP UUID was returned; the saved file was not changed." >&2
fi
```

## References

- [Kong Identity directories](https://developer.konghq.com/identity/directories/)
- [kongctl adopt identity](https://developer.konghq.com/kongctl/adopt/identity/)
- [OIDC attribution for AI cost management](https://developer.konghq.com/ai-cost-management/oidc-attribution/)
- [Trusted IdP API](https://developer.konghq.com/how-to/get-started-with-token-vault/)
