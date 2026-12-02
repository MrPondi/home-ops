# Bootstrap

Builds the cluster from a freshly installed Talos node up to the point where Flux takes over.
Everything after that (every app under `kubernetes/apps/`) is reconciled from Git.

## Prerequisites

- The Proxmox VM for `k8s-0` exists (`terraform/proxmox/`) and boots the Talos nocloud ISO
  (`mise run //talos:download-image`).
- CLI tools installed (`brew bundle`, `mise install`) and the mise env loaded (`KUBECONFIG`,
  `TALOSCONFIG`, `.secrets.env`).
- A `talosconfig` at the repo root whose `endpoints` and `nodes` list the control-plane addresses.
- The Bitwarden CLI is logged in (`bw login`). Every stage that needs secrets unlocks it through
  the hidden `//:bitwarden` task (a local `bw serve` on `:8087`): `vals` resolves the `ref+bw://`
  references in `talos/secrets.yaml` (the Talos secrets bundle) and in the seeded Secrets.
- For a brand-new cluster, `mise run //bootstrap:gen-secrets` first writes a fresh Talos secrets
  bundle into the fields `talos/secrets.yaml` references. Never run it against a live cluster: its configs would stop matching.

## Run

```sh
mise run //bootstrap:cluster
```

The task asks for confirmation and then runs these stages in order. Each stage is idempotent, so a
failed run can be restarted from the beginning.

| Stage             | What it does                                                                                                                                        |
| ----------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| `nodes`           | Renders and applies the Talos config to every node in `talosconfig` (`--insecure`); skips nodes that are already configured.                        |
| `k8s`             | Runs `talosctl bootstrap` on the first endpoint until etcd reports `AlreadyExists`.                                                                 |
| `kubeconfig node` | Fetches a kubeconfig pointing straight at the node (`:6443`), because the `k8s.internal` VIP only exists once Cilium runs.                          |
| `base`            | Waits for the API server and nodes, applies `kustomize/apps` (seed secrets, through `//:template`) and the CRDs listed in `helmfile/crds.yaml`.     |
| `apps`            | `helmfile sync` of `helmfile/apps.yaml`: cilium → coredns → cert-manager → external-secrets (+ ClusterSecretStore) → flux-operator → flux-instance. |
| `kubeconfig`      | Re-fetches the kubeconfig against the Cilium-backed `k8s.internal` VIP.                                                                             |

Helm values come from the app's own `kubernetes/apps/**/helmrelease.yaml` (see
`helmfile/templates/release.yaml.gotmpl`), so bootstrap and Flux install the same chart versions.

### Seeded secrets

`kustomize/apps/` creates the Secrets that must exist before external-secrets runs:

| Namespace          | Secret                        | Used by                                                   |
| ------------------ | ----------------------------- | --------------------------------------------------------- |
| `external-secrets` | `bitwarden-access-token`      | the `bitwarden-secretsmanager` ClusterSecretStore         |
| `network`          | `cloudflare-tunnel-id-secret` | `postBuild.substituteFrom` in `network/cloudflare-tunnel` |

Flux pulls this public repository over HTTPS, so it needs no deploy key.

## After Flux takes over

- **App data (kopiur):** `Restore` objects use `onMissingSnapshot: Continue`, so apps restore their
  PVCs from the latest snapshot on first deploy without manual steps. See AGENTS.md "Kopiur backups".
- **Postgres (CNPG):** `components/postgres` Clusters recover from their S3 backups. A net-new
  database with no backup yet needs the temporary `components.postgres/cnpg: init` label. See
  `kubernetes/components/postgres/README.md`.
- Check that nothing is stuck: `flux get kustomizations -A` and `flux get helmreleases -A`.
