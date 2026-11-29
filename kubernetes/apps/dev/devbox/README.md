# devbox

A headless dev box. A [Paseo](https://paseo.sh) daemon runs coding agents (claude, codex, opencode) in the cluster, so they keep working while your PC sleeps. VS Code connects over Remote-SSH to inspect or edit what they produced, including devcontainers with "Reopen in Container".

Image: `ghcr.io/mrpondi/devbox`, built from [`containers/devbox/`](../../../../containers/devbox/) by `.github/workflows/devbox-image.yaml`.

## Layout

One StatefulSet pod (`devbox-0`) with three containers:

| Container | What it does                                                                                                                             |
| --------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| `dind`    | `docker:dind`, **privileged**. Runs the dockerd that devcontainers and compose stacks use. Socket: `/run/dind/docker.sock` (group 1000). |
| `paseo`   | The Paseo daemon on `:6767`, exposed as `https://paseo.pondi.dev` (envoy-internal, password auth).                                       |
| `ssh`     | sshd on `:2222` as uid 1000. LoadBalancer `10.0.30.134` / `devbox.pondi.dev:22`. Public keys only.                                       |

Volumes:

- **`home-devbox-0`** (50Gi, kopiur hourly backups): mounted at `/home/paseo` in **all three** containers. It holds the agent credentials, the ssh host key and `~/workspace`. The path has to be identical in every container, because dockerd resolves bind mounts inside the dind container. A devcontainer's `..:/workspace` only works if `~/workspace/...` exists at the same path there.
- **`docker-devbox-0`** (100Gi, **not backed up**): `/var/lib/docker`. It holds images, build cache and compose volumes, including the dev MariaDB data.

Network (`dev` is a fail-closed namespace):

- **Ingress:** envoy-internal → 6767; LAN, VPN and mgmt CIDRs → 2222.
- **Egress:** internet on all ports. RFC1918 ranges are blocked, so agents can't reach the LAN, cluster services or MinIO. Traffic from the dind containers is SNATed to the pod IP, so the same policy applies to it.

## Secrets

Bitwarden item `devbox` → Secret `devbox-secret`:

- `CLAUDE_CODE_OAUTH_TOKEN`: the Claude Code subscription token from `claude setup-token`. The paseo container gets it as an env var, so every agent Paseo starts inherits it. sshd clears the container env for sessions, so the ssh container's startup script writes the token to `~/.ssh/environment`, and `PermitUserEnvironment` lets only that name through. SSH and VS Code terminals get it that way. No `claude /login` is needed.
- `PASEO_PASSWORD`: the password the Paseo clients use.
- `SSH_AUTHORIZED_KEYS`: one public key per line. `~/.ssh/authorized_keys` is rewritten from it every time the ssh container starts, so keys added by hand don't survive a restart.

## First run

```sh
ssh paseo@devbox.pondi.dev
claude            # already authenticated via CLAUDE_CODE_OAUTH_TOKEN; first run only does onboarding
codex login       # optional, stored in ~/.codex
gh auth login && gh auth setup-git
git config --global user.name "…" && git config --global user.email "…"
mkdir -p ~/workspace
```

Every login is stored on the home PVC, so it survives restarts and gets backed up.

## Clients

- **Paseo app (desktop or mobile):** Settings → Add host. Choose either:
    - a direct connection to `https://paseo.pondi.dev` with `PASEO_PASSWORD`, or
    - Remote SSH: `ssh://paseo@devbox.pondi.dev?daemonPort=6767`.
      Off-LAN, connect the UniFi VPN first. The relay is disabled.
- **VS Code:** use Remote-SSH to `paseo@devbox.pondi.dev`, open `~/workspace/<project>`, then run "Dev Containers: Reopen in Container". Forwarded ports (e.g. Frappe :8000) go through the SSH tunnel.

## Multiple projects

Each project is a folder under `~/workspace` with its own compose stack inside the shared dind, the same model as Docker Desktop. Don't publish host ports in compose files; use VS Code port forwarding instead, so projects can't collide.

Paseo uses a single daemon. The project is the working directory you pick when you start an agent.

Capacity: `dind` is limited to 12Gi, which fits about 3–4 running Frappe stacks. Stop idle ones with `docker compose -p <name> stop`.

## Frappe

Agents run in the `paseo` container, not inside the devcontainer. They edit the same files, but they reach bench through the compose stack. Put this in each project's `AGENTS.md`/`CLAUDE.md`:

```sh
docker compose -f .devcontainer/docker-compose.yml exec -w /workspace/development/frappe-bench frappe bench --site <site> run-tests --app <app>
```

A Paseo worktree outside `frappe-bench/apps/` isn't installed in the bench. For Frappe, keep one agent per project working in the main checkout.

## Notes

- **Docker storage:** dockerd keeps its data in `/var/lib/docker/data`, a subdirectory of the volume. It has to stay off the volume root: dockerd chmods its data root, which would otherwise make kubelet re-apply group ownership to every image layer on the next restart.
- **Docker networks:** they come from `172.16.0.0/12` in /24 blocks. Docker's default pools fall back to `192.168.0.0/16`, which would swallow the LAN.
- **Backups:** `~/.kopiaignore` is created on the first start of the ssh container. It excludes caches, `node_modules`, venvs and `.vscode-server` from the hourly snapshots; edit it as you like.
- **Alerts:** `dev` is fail-closed. An agent or devcontainer trying to reach a LAN or cluster address produces `POLICY_DENIED` drops, and `CiliumPolicyEgressDrops` pages at critical severity. That's expected; add an allow rule if the access is wanted.
- **Image updates:** the HelmRelease pins `ghcr.io/mrpondi/devbox:rolling@sha256:…`. Renovate opens a digest PR whenever the image is rebuilt on `main`.

## Operations

- **Shell into a container:** `kubectl exec -it -n dev devbox-0 -c paseo -- bash`.
- **Check Docker:** `docker info` from the `paseo` or `ssh` container.
- **Snapshot now:** `kubectl kopiur snapshot now -n dev --policy devbox`.
- **Free up space in the docker volume:** `docker system prune -a` (or `docker builder prune`).
- **Security:** `dind` is privileged, so anything that escapes it has root on k8s-0. Only run agents and code you'd run on your own PC.
