# devbox

A headless dev box. Harness sidecars ([T3 Code](https://t3.codes); [Paseo](https://paseo.sh) is available but disabled) run coding agents (claude, codex, opencode, agy) in the cluster, so they keep working while your PC sleeps. VS Code connects over Remote-SSH to inspect or edit what they produced, including devcontainers with "Reopen in Container".

Images, built from [`containers/devbox/`](../../../../containers/devbox/) with `docker buildx bake` (`docker-bake.hcl`) by `.github/workflows/devbox-image.yaml`:

- `ghcr.io/mrpondi/devbox` (`Dockerfile`): the shared base. Agent CLIs (claude, codex, opencode, agy), Docker CLI, gh, mise, kubectl, krew, the Homebrew and krew-index seed and sshd.
- `ghcr.io/mrpondi/devbox-paseo` (`harnesses/paseo/Dockerfile`): `devbox` plus the Paseo daemon (still built; its component is disabled).
- `ghcr.io/mrpondi/devbox-t3code` (`harnesses/t3code/Dockerfile`): `devbox` plus the `t3` server (release tarball, pinned).

A harness starts its agents as child processes in its own container, so every harness Dockerfile starts `FROM devbox`; bake supplies that as a named context pointing at the base target of the same build. A new harness is a `harnesses/<name>/Dockerfile` plus a target in `docker-bake.hcl`.

## Layout

One StatefulSet pod (`devbox-0`) with these containers:

| Container | What it does                                                                                                                             |
| --------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| `devbox`  | sshd on `:2222` as `dev` (uid 1000). LoadBalancer `10.0.30.134` / `devbox.pondi.dev:22`. Public keys only.                               |
| `dind`    | `docker:dind`, **privileged**. Runs the dockerd that devcontainers and compose stacks use. Socket: `/run/dind/docker.sock` (group 1000). |
| `paseo`   | Harness (**disabled**): the Paseo daemon on `:6767`, exposed as `https://paseo.pondi.dev` (envoy-internal, password auth).               |
| `t3code`  | Harness: `t3 serve` on `:3773`, exposed as `https://t3.pondi.dev` (envoy-internal, device pairing).                                      |

Volumes:

- **`home-devbox-0`** (50Gi, kopiur hourly backups): mounted at `/home/dev` in **every** container. It holds the agent credentials, the ssh host key and `~/workspace`. The path has to be identical in every container, because dockerd resolves bind mounts inside the dind container. A devcontainer's `..:/workspace` only works if `~/workspace/...` exists at the same path there.
- **`devbox-tools`** (10Gi, **not backed up**): `/home/linuxbrew` in `devbox` and each harness. It holds the Homebrew prefix, `MISE_DATA_DIR` and `KREW_ROOT`. Every container built from the devbox image runs `devbox-tools-seed` from its entrypoint (`devbox-entrypoint`, under a lock on the volume): on first start it copies the Homebrew prefix and the krew plugin index staged in the image onto the volume, and links `~/.krew` to `KREW_ROOT`. Nothing already on the volume is overwritten, so a `brew update` or `kubectl krew update` sticks. `brew` drops `KREW_ROOT` from the environment of the commands it runs, so `brew bundle`'s `krew` entries only find the plugins through `~/.krew`.
- **`devbox-scratch`** (10Gi, **not backed up**): `/scratch` in `devbox` and each harness. It holds the agents' temp dirs, which would otherwise live on the `/tmp` emptyDir and vanish with the pod: when `/scratch` is mounted, `devbox-entrypoint` exports `CLAUDE_CODE_TMPDIR=/scratch` (Claude Code then keeps its scratchpads and task output in `/scratch/claude-1000`, a `0700` directory it creates itself) and links `/tmp/opencode` to `/scratch/opencode` (opencode only follows `os.tmpdir()`). `/etc/profile.d/devbox-tools.sh` exports the same variable for SSH sessions, whose environment sshd clears. Nothing prunes it, so clear old session folders when it fills up.
- **`docker-devbox-0`** (100Gi, **not backed up**): `/var/lib/docker`. It holds images, build cache and compose volumes, including the dev MariaDB data.

Network (`dev` is a fail-closed namespace):

- **Ingress:** LAN, VPN and mgmt CIDRs → 2222; envoy-internal → each enabled harness port (6767 for Paseo, 3773 for T3 Code, from each harness's own CNP).
- **Egress:** internet on all ports. RFC1918 ranges are blocked, so agents can't reach the LAN, cluster services or MinIO. Traffic from the dind containers is SNATed to the pod IP, so the same policy applies to it.

## Harnesses

Each harness is a kustomize component in [`app/harnesses/`](./app/harnesses/): a patch that adds its container (and its `devbox-tools` and `devbox-scratch` mounts) to the HelmRelease, its Service and HTTPRoute, and an additive CNP for its port. [`app/kustomization.yaml`](./app/kustomization.yaml) lists the enabled ones under `components` (currently only `t3code`). Comment one out to stop running it; enable several to run them side by side.

Turning a harness on or off is an in-place upgrade of the `devbox` HelmRelease: the pod restarts with the new set of containers, and the PVCs and kopiur backups stay as they are. Agents running at that moment are killed. Each harness keeps its own state on the home PVC (`~/.paseo` for Paseo, `~/.t3` for T3 Code), so it picks up where it left off when re-enabled. Harnesses share logins, `~/workspace`, Docker and tools, but not each other's agents or threads; don't point two of them at the same checkout at once.

## Secrets

Bitwarden item `devbox` → Secret `devbox-secret`:

- `CLAUDE_CODE_OAUTH_TOKEN`: the Claude Code subscription token from `claude setup-token`. Every harness container gets it as an env var, so every agent a harness starts inherits it. sshd clears the container env for sessions, so the devbox container's startup script writes the token to `~/.ssh/environment`, and `PermitUserEnvironment` lets only that name through. SSH and VS Code terminals get it that way. No `claude /login` is needed.
- `PASEO_PASSWORD`: the password the Paseo clients use (kept so the Paseo harness can be re-enabled).
- `SSH_AUTHORIZED_KEYS`: one public key per line. `~/.ssh/authorized_keys` is rewritten from it every time the devbox container starts, so keys added by hand don't survive a restart.

## First run

```sh
ssh dev@devbox.pondi.dev
claude            # already authenticated via CLAUDE_CODE_OAUTH_TOKEN; first run only does onboarding
codex login       # optional, stored in ~/.codex
agy               # optional: Antigravity CLI, signs in with Google on first run, stored in ~/.gemini
gh auth login && gh auth setup-git
git config --global user.name "…" && git config --global user.email "…"
mkdir -p ~/workspace
```

Every login is stored on the home PVC, so it survives restarts and gets backed up.

## Clients

- **Paseo app (desktop or mobile, only with the Paseo harness enabled):** Settings → Add host. Choose either:
    - a direct connection to `https://paseo.pondi.dev` with `PASEO_PASSWORD`, or
    - Remote SSH: `ssh://dev@devbox.pondi.dev?daemonPort=6767`.
      Off-LAN, connect the UniFi VPN first. `PASEO_RELAY_ENABLED` is `"true"`, so the Paseo relay is on as well.
- **T3 Code app (desktop, mobile or `app.t3.codes`):** there's no shared password; each device pairs once. Create a one-time pairing link for the public URL (the link `t3 serve` logs at startup points at the pod IP):

    ```sh
    kubectl exec -n dev devbox-0 -c t3code -- t3 auth pairing create --base-url https://t3.pondi.dev
    ```

    Open the printed `Pair URL` on the device (or paste it into the app). Treat it like a password. Off-LAN, connect the UniFi VPN first; T3 Connect (the hosted relay) isn't set up. Manage or revoke devices under Settings → Sharing & access, or with `t3 auth session list/revoke` in the same container.

    **Open in VS Code** from the desktop app links to `ssh-remote+dev@devbox-0.local` (sshd also listens on :22 inside the pod, which makes T3 advertise it). Map that name in the SSH config VS Code uses:

    ```
    Host devbox-0.local
      HostName devbox.pondi.dev
      User dev
    ```

    Don't add an SSH route to the environment in T3 instead: T3 would launch its own server over SSH in the `devbox` container, on the same `~/.t3` state as the running one.

- **VS Code:** use Remote-SSH to `dev@devbox.pondi.dev`, open `~/workspace/<project>`, then run "Dev Containers: Reopen in Container". Forwarded ports (e.g. Frappe :8000) go through the SSH tunnel.

## Multiple projects

Each project is a folder under `~/workspace` with its own compose stack inside the shared dind, the same model as Docker Desktop. Don't publish host ports in compose files; use VS Code port forwarding instead, so projects can't collide.

Each harness uses a single server. The project is the working directory you pick when you start an agent (Paseo) or add as a project (T3 Code).

Capacity: `dind` is limited to 12Gi, which fits about 3–4 running Frappe stacks. Stop idle ones with `docker compose -p <name> stop`.

## Frappe

Agents run in their harness container (e.g. `t3code`), not inside the devcontainer. They edit the same files, but they reach bench through the compose stack. Put this in each project's `AGENTS.md`/`CLAUDE.md`:

```sh
docker compose -f .devcontainer/docker-compose.yml exec -w /workspace/development/frappe-bench frappe bench --site <site> run-tests --app <app>
```

A Paseo worktree outside `frappe-bench/apps/` isn't installed in the bench. For Frappe, keep one agent per project working in the main checkout.

## Notes

- **Docker storage:** dockerd keeps its data in `/var/lib/docker/data`, a subdirectory of the volume. It has to stay off the volume root: dockerd chmods its data root, which would otherwise make kubelet re-apply group ownership to every image layer on the next restart.
- **Docker networks:** they come from `172.16.0.0/12` in /24 blocks. Docker's default pools fall back to `192.168.0.0/16`, which would swallow the LAN.
- **Backups:** `~/.kopiaignore` is created on the first start of the devbox container. It excludes caches, `node_modules`, venvs and `.vscode-server` from the hourly snapshots; edit it as you like.
- **Alerts:** `dev` is fail-closed. An agent or devcontainer trying to reach a LAN or cluster address produces `POLICY_DENIED` drops, and `CiliumPolicyEgressDrops` pages at critical severity. That's expected; add an allow rule if the access is wanted.
- **Image updates:** the HelmRelease pins `ghcr.io/mrpondi/devbox:rolling@sha256:…` and each harness component pins its own `devbox-<harness>:rolling@sha256:…`. Builds on `main` move `:rolling` and Renovate opens the digest PRs. A manual run of the workflow on a branch (`gh workflow run devbox-image.yaml --ref <branch>`) pushes only `:sha-<commit>` tags, so a PR that changes the images can pin the digests from its own build without moving `:rolling` ahead of the merge.

## Operations

- **Shell into a container:** `kubectl exec -it -n dev devbox-0 -c devbox -- bash` (or `-c paseo` / `-c t3code` for a harness). Harness CLIs exist only in their own container: run `paseo …` and `t3 …` commands there, not over SSH.
- **Check Docker:** `docker info` from the `devbox` or a harness container.
- **Snapshot now:** `kubectl kopiur snapshot now -n dev --policy devbox`.
- **Free up space in the docker volume:** `docker system prune -a` (or `docker builder prune`).
- **Security:** `dind` is privileged, so anything that escapes it has root on k8s-0. Only run agents and code you'd run on your own PC.
