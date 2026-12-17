# Step 1. Prerequisites

## Purpose

Set `LABS_DIR` to the `labs` directory and confirm the tools this lab uses. This lab is `$LABS_DIR/05-entra-id-oidc`. The shared `.env` is `$LABS_DIR/.env`.

Use `kongctl` 1.28.1. Open WebUI runs in Docker. Native Linux with Docker Engine is the primary path. Docker Desktop, including WSL that uses Docker Desktop, is the other path. Step 3 has a Compose file for each. Do not start both.

## What will be created or modified

Nothing is created in Konnect. The shell gains `LABS_DIR` and, when the tools are missing, `kongctl` and `jq`.

## Required prerequisites

A Linux shell that can run `bash`, `curl`, and `openssl`. Docker must already be running. Open WebUI is started in step 3. The steps do not install Docker.

An Identity directory is not part of a new organization. Step 7 creates `default` when none exists, adopts it when it exists and is unmanaged, and reuses it when it is already managed. This step does not create a directory.

The shared `.env` already has the Konnect token, `AI_GATEWAY_ID`, `PROXY`, and `OPENAI_API_KEY` from the earlier labs. Step 2 adds the Entra ID names:

| Name | Where the value comes from |
|---|---|
| `STS_LAB05_ENTRA_TENANT_ID` | Directory tenant ID of the Kong AI Gateway app registration. |
| `STS_LAB05_KONG_CLIENT_ID` | Application client ID of the Kong AI Gateway app registration. This is the token audience. |
| `STS_LAB05_OPENWEBUI_CLIENT_ID` | Application client ID of the Open WebUI app registration. |
| `STS_LAB05_OPENWEBUI_CLIENT_SECRET` | Client secret **Value** of the Open WebUI app registration. Open WebUI uses it. Kong does not. |

Leave those four empty until step 2. Do not put them in a committed file.

> **Replace `/path/to/labs` with the location of the `labs` directory on your machine before you run either block.** Later steps prefix this lab with `$LABS_DIR/05-entra-id-oidc`.

## Commands to preview changes

There is no `kongctl` plan in this step.

## Commands to apply changes

Debian or Ubuntu, including Ubuntu on WSL:

```bash
export LABS_DIR="/path/to/labs"
export PATH="$HOME/.local/bin:$PATH"

if ! command -v kongctl >/dev/null; then
  if ! command -v unzip >/dev/null && ! command -v bsdtar >/dev/null; then
    sudo apt-get update
    sudo apt-get install -y unzip
  fi
  curl -fsSL https://get.konghq.com/kongctl -o /tmp/kongctl-install.sh
  sh /tmp/kongctl-install.sh --version v1.28.1
  hash -r
fi

kongctl version --full

if ! command -v jq >/dev/null; then
  sudo apt-get update
  sudo apt-get install -y jq
fi

jq --version
openssl version
docker info >/dev/null
echo "Docker is running"
```

RHEL:

```bash
export LABS_DIR="/path/to/labs"
export PATH="$HOME/.local/bin:$PATH"

if ! command -v kongctl >/dev/null; then
  if ! command -v unzip >/dev/null && ! command -v bsdtar >/dev/null; then
    sudo dnf install -y unzip
  fi
  curl -fsSL https://get.konghq.com/kongctl -o /tmp/kongctl-install.sh
  sh /tmp/kongctl-install.sh --version v1.28.1
  hash -r
fi

kongctl version --full

if ! command -v jq >/dev/null; then
  sudo dnf install -y jq
fi

jq --version
openssl version
docker info >/dev/null
echo "Docker is running"
```

## Commands to verify configuration

`kongctl version --full` prints `1.28.1`. `jq --version` and `openssl version` print a version. `docker info` succeeds.

Confirm the Data Plane is already connected. This command does not change it. Scenario 2 needs runtime 2.3 or newer because `principals.jit` was added in AI Gateway 2.3.0. Scenario 3 uses that same runtime: its request limit is a CEL expression on the policy. Scenario 1 can run on an earlier 2.x runtime.

```bash
set -a
source "$LABS_DIR/.env"
set +a

kongctl get ai-gateway nodes \
  --gateway-id "$AI_GATEWAY_ID" \
  --output json \
  --jq '.[] | {hostname, version, compatibility: .compatibility_status.state, sync: .config_sync.state}'
```

## Expected results

The version commands succeed. `echo "$LABS_DIR"` prints the absolute path of the shared `labs` directory. The node list shows the local Data Plane. `sync` is `STATE_IN_SYNC` before you test a model in later steps. If `version` is older than `2.3.0`, stop before step 8.

## Explanation of the behavior

No gateway resource from this lab exists yet. Step 4 loads the Konnect PAT and the OpenAI key from the shared `.env`. Do not copy either secret into `~/.config/kongctl/config.yaml` or into a command line.
