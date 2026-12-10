# devbox

A headless dev box. A harness sidecar ([T3 Code](https://t3.codes)) runs coding agents (claude, codex, opencode, agy) in the cluster, so they keep working while your PC sleeps. VS Code connects over Remote-SSH to inspect or edit what they produced, including devcontainers with "Reopen in Container".

Images, built from [`containers/devbox/`](../../../../containers/devbox/) with `docker buildx bake` (`docker-bake.hcl`) by `.github/workflows/devbox-image.yaml`:

- `ghcr.io/mrpondi/devbox` (`Dockerfile`): the shared base. Agent CLIs (claude, codex, opencode, agy), Docker CLI, gh, mise, kubectl, krew, the Homebrew and krew-index seed and sshd.
- `ghcr.io/mrpondi/devbox-t3code` (`harnesses/t3code/Dockerfile`): `devbox` plus the `t3` server (release tarball, pinned).

A harness starts its agents as child processes in its own container, so every harness Dockerfile starts `FROM devbox`; bake supplies that as a named context pointing at the base target of the same build. A new harness is a `harnesses/<name>/Dockerfile` plus a target in `docker-bake.hcl`.

## Layout

Two Flux Kustomizations in [`ks.yaml`](./ks.yaml), each a StatefulSet with one pod:

| Kustomization / pod             | Container | What it does                                                                                                                                                              |
| ------------------------------- | --------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `devbox` (`devbox-0`)           | `devbox`  | sshd on `:2222` as `dev` (uid 1000). LoadBalancer `10.0.30.134` / `devbox.pondi.dev:22`. Public keys only.                                                                |
|                                 | `t3code`  | Harness: `t3 serve` on `:3773`, exposed as `https://t3.pondi.dev` (envoy-internal, device pairing).                                                                       |
| `devbox-dind` (`devbox-dind-0`) | `app`     | `docker:dind`, **privileged**. Runs the dockerd that devcontainers and compose stacks use, on `tcp://devbox-dind:2375` (`DOCKER_HOST` in the image). Depends on `devbox`. |
|                                 | `proxy`   | Traefik on `:8880`, routing HTTP from envoy-internal to compose containers by their Docker labels. See [Web access](#web-access).                                         |

dind runs in its own pod, so restarting `devbox` (image bumps, harness changes) no longer stops every running container, and vice versa. Ports published by compose stacks live on the `devbox-dind` pod: reach them as `devbox-dind:<port>`, not `localhost`.

Volumes:

- **`home-devbox-0`** (50Gi, kopiur hourly backups): mounted at `/home/dev` in **every** container, `devbox-dind-0` included (`existingClaim`; RWO works because both pods run on the single node). It holds the agent credentials, the ssh host key and `~/workspace`. The path has to be identical everywhere, because dockerd resolves bind mounts inside the dind pod. A devcontainer's `..:/workspace` only works if `~/workspace/...` exists at the same path there.
- **`devbox-tools`** (10Gi, **not backed up**): `/home/linuxbrew` in `devbox` and each harness. It holds the Homebrew prefix, `MISE_DATA_DIR` and `KREW_ROOT`. Every container built from the devbox image runs `devbox-tools-seed` from its entrypoint (`devbox-entrypoint`, under a lock on the volume): on first start it copies the Homebrew prefix and the krew plugin index staged in the image onto the volume, and links `~/.krew` to `KREW_ROOT`. Nothing already on the volume is overwritten, so a `brew update` or `kubectl krew update` sticks. `brew` drops `KREW_ROOT` from the environment of the commands it runs, so `brew bundle`'s `krew` entries only find the plugins through `~/.krew`.
- **`devbox-scratch`** (10Gi, **not backed up**): `/scratch` in `devbox` and each harness. It holds the agents' temp dirs, which would otherwise live on the `/tmp` emptyDir and vanish with the pod: when `/scratch` is mounted, `devbox-entrypoint` exports `CLAUDE_CODE_TMPDIR=/scratch` (Claude Code then keeps its scratchpads and task output in `/scratch/claude-1000`, a `0700` directory it creates itself) and links `/tmp/opencode` to `/scratch/opencode` (opencode only follows `os.tmpdir()`). `/etc/profile.d/devbox-tools.sh` exports the same variable for SSH sessions, whose environment sshd clears. Nothing prunes it, so clear old session folders when it fills up.
- **`docker-devbox-dind-0`** (100Gi, **not backed up**): `/var/lib/docker` in `devbox-dind-0`. It holds images, build cache and compose volumes, including the dev MariaDB data.

Network (`dev` is a fail-closed namespace):

- **Ingress (`devbox`):** LAN, VPN and mgmt CIDRs → 2222; envoy-internal → each enabled harness port (3773 for T3 Code, from the harness's own CNP).
- **Ingress (`devbox-dind`):** from the `devbox` pod on all ports (the unauthenticated Docker API on 2375 plus published compose ports), and from envoy-internal on 8880 only (the `proxy` container). The proxy talks to dockerd over the pod's loopback, so nothing new can reach 2375.
- **Egress:** everything, for both pods. Traffic from the dind containers is SNATed to the `devbox-dind` pod IP, so its policy applies to it.

## Harnesses

Each harness is a kustomize component in [`app/harnesses/`](./app/harnesses/): a patch that adds its container (and its `devbox-tools` and `devbox-scratch` mounts) to the HelmRelease, its Service and HTTPRoute, and an additive CNP for its port. [`app/kustomization.yaml`](./app/kustomization.yaml) lists the enabled ones under `components` (currently only `t3code`). A new harness is a component directory there plus an entry in that list.

Turning a harness on or off is an in-place upgrade of the `devbox` HelmRelease: the pod restarts with the new set of containers, and the PVCs and kopiur backups stay as they are. Agents running at that moment are killed; Docker containers keep running in `devbox-dind`. Each harness keeps its own state on the home PVC (`~/.t3` for T3 Code).

## Secrets

Bitwarden item `devbox` → Secret `devbox-secret`:

- `CLAUDE_CODE_OAUTH_TOKEN`: the Claude Code subscription token from `claude setup-token`. Every harness container gets it as an env var, so every agent a harness starts inherits it. sshd clears the container env for sessions, so the devbox container's startup script writes the token to `~/.ssh/environment`, and `PermitUserEnvironment` lets only that name through. SSH and VS Code terminals get it that way. No `claude /login` is needed.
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
- **Browser:** a compose stack that opted into the proxy (see [Web access](#web-access)) is at its own hostname on envoy-internal, e.g. `https://frappe.pondi.dev`, from the LAN or the VPN. It doesn't need VS Code or any port forwarding.

## Multiple projects

Each project is a folder under `~/workspace` with its own compose stack inside the shared dind, the same model as Docker Desktop. Don't publish host ports in compose files; use the proxy ([Web access](#web-access)) or VS Code port forwarding instead, so projects can't collide.

The harness uses a single server. The project is the working directory you add as a project in T3 Code.

Capacity: `dind` is limited to 12Gi, which fits about 3–4 running Frappe stacks. Stop idle ones with `docker compose -p <name> stop`.

## Web access

The `proxy` container in `devbox-dind-0` is Traefik with only its Docker provider enabled. It reads container labels from the pod's own dockerd (`tcp://127.0.0.1:2375`) and proxies to the container's IP on its compose network, which the pod can reach directly because the Docker bridges live in its network namespace. Nothing is published on the dind host, so projects can't collide on ports. Only containers labelled `traefik.enable=true` get a route.

To expose a project:

1. Add its hostname under `route.proxy.hostnames` in [`dind/helmrelease.yaml`](./dind/helmrelease.yaml) (a first-level `*.pondi.dev` name, which the gateway's wildcard certificate covers). external-dns creates the record. The HTTPRoute sends every listed hostname to the proxy, and the proxy picks the container by `Host`.
2. Label the container in a compose file of the project (see [Frappe](#frappe) for a full example). Router, service and middleware names are global across all projects, so prefix them with the project name:

    ```yaml
    services:
        web:
            labels:
                traefik.enable: "true"
                traefik.http.routers.myproj.rule: Host(`myproj.pondi.dev`)
                traefik.http.services.myproj.loadbalancer.server.port: "3000"
                # only if the container sits on more than one network:
                # traefik.docker.network: myproj_default
    ```

3. `docker compose up -d` to recreate the container with the labels. The proxy picks them up within seconds; `kubectl logs -n dev devbox-dind-0 -c proxy` shows configuration errors.

The proxy doesn't trust incoming `X-Forwarded-*` headers (envoy's pod IP isn't stable), so it sets `X-Forwarded-Proto: http` itself. An app that builds absolute URLs from it needs a `headers.customrequestheaders.X-Forwarded-Proto: https` middleware, as in the Frappe example. Every request reaches it over envoy-internal's HTTPS listener anyway. Websockets pass through. Stopping a stack removes its routes (Traefik answers 404); when VS Code's `shutdownAction` is `stopCompose`, closing the window does that.

## Frappe

Agents run in their harness container (e.g. `t3code`), not inside the devcontainer. They edit the same files, but they reach bench through the compose stack. Put this in each project's `AGENTS.md`/`CLAUDE.md`:

```sh
docker compose -f .devcontainer/docker-compose.yml exec -w /workspace/development/frappe-bench frappe bench --site <site> run-tests --app <app>
```

A worktree outside `frappe-bench/apps/` isn't installed in the bench. For Frappe, keep one agent per project working in the main checkout.

### Frappe in the browser

`https://frappe.pondi.dev` (the hostname is already in the HTTPRoute) serves the `frappe_docker` devcontainer stack: web on the frappe container's `:8000`, `/socket.io` on `:9000`. This takes three changes in that project, which lives outside this repo:

1. **Labels**: add `.devcontainer/docker-compose.devbox.yml` and list it in `devcontainer.json` (`"dockerComposeFile": ["./docker-compose.yml", "./docker-compose.devbox.yml"]`), so VS Code and plain `docker compose` create the same container:

    ```yaml
    services:
        frappe:
            labels:
                traefik.enable: "true"
                traefik.http.routers.frappe.rule: Host(`frappe.pondi.dev`)
                traefik.http.routers.frappe.service: frappe
                traefik.http.routers.frappe.middlewares: frappe-site
                traefik.http.services.frappe.loadbalancer.server.port: "8000"
                traefik.http.routers.frappe-socketio.rule: Host(`frappe.pondi.dev`) && PathPrefix(`/socket.io`)
                traefik.http.routers.frappe-socketio.service: frappe-socketio
                traefik.http.routers.frappe-socketio.middlewares: frappe-site
                traefik.http.services.frappe-socketio.loadbalancer.server.port: "9000"
                # socket.io namespaces are site names; without this it derives one from the Origin (frappe.pondi.dev)
                traefik.http.middlewares.frappe-site.headers.customrequestheaders.X-Frappe-Site-Name: development.localhost
                # Frappe builds absolute URLs from it; the proxy doesn't trust envoy's
                traefik.http.middlewares.frappe-site.headers.customrequestheaders.X-Forwarded-Proto: https
    ```

2. **Site config**, in the frappe container from `frappe-bench`:

    ```sh
    # The dev server's desk connects socket.io to <origin>:<socketio_port>. 443 keeps it on the proxy.
    # Only the site config: the socket.io server reads its listen port from common_site_config (stays 9000).
    bench --site development.localhost set-config -p socketio_port 443
    # socket.io calls back into Frappe on 127.0.0.1:8000 instead of the browser's Origin (envoy hairpin)
    bench set-config -g webserver_host 127.0.0.1
    ```

    With `socketio_port` at 443, realtime (progress bars, list refresh) only works through `frappe.pondi.dev`, not through a VS Code forward of :8000. Pages still load there. Undo with `bench --site development.localhost set-config -p socketio_port 9000`.

3. **Keep it running without VS Code**: set `"shutdownAction": "none"` in `devcontainer.json`, so closing the window no longer stops the stack, and start bench detached, from `~/workspace/frappe_docker` in any devbox or harness shell:

    ```sh
    docker compose -f .devcontainer/docker-compose.yml -f .devcontainer/docker-compose.devbox.yml up -d
    docker compose -f .devcontainer/docker-compose.yml -f .devcontainer/docker-compose.devbox.yml exec -d -w /workspace/development/frappe-bench frappe bash -c 'bench start > logs/bench-start.log 2>&1'
    ```

    Nothing restarts `bench start` when `devbox-dind-0` restarts (the containers stop with it). Run both commands again after that. Don't run a second `bench start` while one is up in a VS Code terminal: the ports are taken.

## Notes

- **Docker storage:** dockerd keeps its data in `/var/lib/docker/data`, a subdirectory of the volume. It has to stay off the volume root: dockerd chmods its data root, which would otherwise make kubelet re-apply group ownership to every image layer on the next restart.
- **Docker networks:** they come from `172.16.0.0/12` in /24 blocks. Docker's default pools fall back to `192.168.0.0/16`, which would swallow the LAN.
- **Backups:** `~/.kopiaignore` is created on the first start of the devbox container. It excludes caches, `node_modules`, venvs and `.vscode-server` from the hourly snapshots; edit it as you like.
- **Alerts:** `dev` is fail-closed. An agent or devcontainer trying to reach a LAN or cluster address produces `POLICY_DENIED` drops, and `CiliumPolicyEgressDrops` pages at critical severity. That's expected; add an allow rule if the access is wanted.
- **Image updates:** the HelmRelease pins `ghcr.io/mrpondi/devbox:rolling@sha256:…` and each harness component pins its own `devbox-<harness>:rolling@sha256:…`. Builds on `main` move `:rolling` and Renovate opens the digest PRs. A manual run of the workflow on a branch (`gh workflow run devbox-image.yaml --ref <branch>`) pushes only `:sha-<commit>` tags, so a PR that changes the images can pin the digests from its own build without moving `:rolling` ahead of the merge.

## Operations

- **Shell into a container:** `kubectl exec -it -n dev devbox-0 -c devbox -- bash` (or `-c t3code` for the harness). Harness CLIs exist only in their own container: run `t3 …` commands there, not over SSH. dockerd: `kubectl exec -it -n dev devbox-dind-0 -- sh`.
- **Check Docker:** `docker info` from the `devbox` or a harness container.
- **Snapshot now:** `kubectl kopiur snapshot now -n dev --policy devbox`.
- **Free up space in the docker volume:** `docker system prune -a` (or `docker builder prune`).
- **Security:** `devbox-dind` is privileged and its API on 2375 is unauthenticated (only the `devbox` pod may reach it), so anything that escapes it has root on k8s-0. Only run agents and code you'd run on your own PC.
