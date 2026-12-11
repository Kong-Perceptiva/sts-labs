# Step 3. Open WebUI

Start Open WebUI and verify Microsoft sign-in before configuring any model. This separates login problems from Data Plane connectivity and model configuration.

## Choose a Compose file

Docker must be running, port 3000 must not be in use by another app, and the four values from step 2 must be set. Use one Compose file at a time: both use the same containers and the named volume `open-webui`.

The browser reaches Open WebUI at `https://localhost:3000`. `open-webui-https` terminates TLS with the certificate and key already in `open-webui/certs` and forwards to the `open-webui` container. Leave `STS_LAB05_OPENWEBUI_PUBLIC_ORIGIN` unset for that localhost URL.

When the browser opens Open WebUI on a private IP, set this in `$LABS_DIR/.env` before starting, with no trailing slash. Use the same origin you registered as the Redirect URI in step 2. On startup the proxy issues a certificate for that address with the lab key.

```bash
STS_LAB05_OPENWEBUI_PUBLIC_ORIGIN=https://<private-ip>:3000
```

| File | Environment |
|---|---|
| `open-webui/docker-compose.linux.yml` | Native Linux with Docker Engine. Adds `host.docker.internal` through `host-gateway`. |
| `open-webui/docker-compose.desktop.yml` | Docker Desktop on Windows, macOS, or Linux, including WSL that uses Docker Desktop. |

Both files pin the same Open WebUI image digest for `linux/amd64` and `linux/arm64`. Set `STS_LAB05_OPENWEBUI_IMAGE` in `$LABS_DIR/.env` only to override it.

Native Linux:

```bash
export COMPOSE_FILE="$LABS_DIR/05-entra-id-oidc/open-webui/docker-compose.linux.yml"
```

Docker Desktop, including WSL with Docker Desktop:

```bash
export COMPOSE_FILE="$LABS_DIR/05-entra-id-oidc/open-webui/docker-compose.desktop.yml"
```

## How Compose configures Microsoft SSO

Both Compose files already configure Microsoft sign-in. The start command reads the values from `$LABS_DIR/.env` with `--env-file` and passes the settings below to Open WebUI. There is nothing to configure in the Open WebUI admin panel for SSO.

- `STS_LAB05_ENTRA_TENANT_ID`, `STS_LAB05_OPENWEBUI_CLIENT_ID`, and `STS_LAB05_OPENWEBUI_CLIENT_SECRET` tell Open WebUI which Entra tenant and app registration to use for sign-in.
- `STS_LAB05_KONG_CLIENT_ID` builds the delegated scope `api://<kong-client-id>/ai.invoke`, which Open WebUI requests so Entra ID issues an access token for Kong. Open WebUI also requests `openid email profile offline_access`. The `offline_access` scope lets Entra ID issue a refresh token, and Compose configures Open WebUI to request the same scopes on refresh.
- `STS_LAB05_OPENWEBUI_PUBLIC_ORIGIN` (default: `https://localhost:3000`) sets the browser URL. Compose appends `/oauth/microsoft/callback` to build the redirect URI, which must match the one registered in step 2.

Compose passes only the settings listed in the service configuration. Do not add a service-level `env_file` for the shared `.env`, which would pass unrelated credentials to the container.

## Start Open WebUI

Validate the selected file without printing interpolated secrets, then start the containers. If you changed `.env` after step 2, reload it first: exported shell variables take precedence over `--env-file`.

```bash
docker compose --env-file "$LABS_DIR/.env" --file "$COMPOSE_FILE" config --quiet \
  && docker compose --env-file "$LABS_DIR/.env" --file "$COMPOSE_FILE" up -d
```

If an older `open-webui` container blocks `up` or still publishes port 3000, replace it only if it is your previous lab instance and it uses the named volume `open-webui`. Stop it with `docker stop open-webui`, remove it with `docker rm open-webui` (no `-v`), then run `up` again. The new app container mounts the same volume at `/app/backend/data` and does not publish a host port. `open-webui-https` publishes `3000`.

For a container already managed by this Compose project, use `up -d --force-recreate` after changing the OAuth environment. `ENABLE_OAUTH_PERSISTENT_CONFIG=false` makes Open WebUI read those settings from the environment at startup.

## Data Plane port on native Linux

Both environments call Kong at `http://host.docker.internal:8000`. The shared `.env` sets `PROXY` to `http://127.0.0.1:8000` for clients on the host. Those are different paths.

Docker Desktop routes `host.docker.internal` to the host, including a port published on `127.0.0.1`. Native Linux maps `host.docker.internal` to the docker bridge address (`host-gateway`). A process listening only on `127.0.0.1` is not reachable at that bridge address.

Check the `PORTS` column for the running Data Plane container.

```bash
docker ps --format 'table {{.Names}}\t{{.Ports}}'
```

| Listen address | What it means |
|---|---|
| `127.0.0.1:8000` | Host clients can connect. A native Linux container using `host.docker.internal` cannot. |
| `0.0.0.0:8000` | The container can connect. The port is also reachable from other machines on the host network. |
| `<docker-bridge-gateway>:8000` | The container can connect. The port is not published on every host interface. |

If the port is published only on `127.0.0.1`, find the default bridge gateway:

```bash
docker network inspect bridge --format '{{(index .IPAM.Config 0).Gateway}}'
```

Add `<gateway>:8000:8000` to the existing Data Plane's port mapping without editing the shared lab files. Keep the loopback binding for the host-side tests that use `PROXY`; do not bind to `0.0.0.0`. Step 6 tests both paths after the model is published.

## Verify sign-in

```bash
docker compose --env-file "$LABS_DIR/.env" --file "$COMPOSE_FILE" ps
docker compose --env-file "$LABS_DIR/.env" --file "$COMPOSE_FILE" logs --tail 40
```

The status of `open-webui` and `open-webui-https` contains `Up`. The proxy port mapping contains `3000->443`.

```bash
docker volume inspect open-webui --format '{{.Name}}'
```

Open [https://localhost:3000](https://localhost:3000). The browser warns on the first visit because `open-webui/certs/localhost.crt` is a lab certificate for `localhost` and `127.0.0.1`. Continue to the page, then sign in with Microsoft as the first test user. The browser passes through the registered callback and returns to the chat page. If you set a private-IP origin, open that `https` URL instead. The proxy certificate for that address is created when the container starts.

Open WebUI creates its local user from the Microsoft profile on that first login. On a new volume, the first account becomes the admin. If a later user stays pending and cannot open models, sign in as the admin and approve that user under **Admin Panel > Users**.

This step does not add a model connection. An empty model list after login is expected.

## References

- [Open WebUI SSO](https://docs.openwebui.com/features/authentication-access/auth/sso/)
- [Open WebUI environment variables](https://docs.openwebui.com/reference/env-configuration/)
- [Compose extra_hosts](https://docs.docker.com/reference/compose-file/services/#extra_hosts)
