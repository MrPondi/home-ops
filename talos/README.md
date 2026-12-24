# Talos

Declarative [Talos Linux](https://www.talos.dev) machine configuration for the cluster, built from
composable multi-document patches. Nothing in this directory is applied automatically; configs are
rendered on demand and pushed to nodes with `talosctl`.

## Layout

| Path                                    | Purpose                                                                   |
| --------------------------------------- | ------------------------------------------------------------------------- |
| `cluster.yaml.j2`                       | Documents applied to every node                                           |
| `controlplane.yaml.j2`                  | Control-plane-only documents, including `machine.type`                    |
| `workers.yaml.j2`                       | Worker-only documents (does not exist yet; created with the first worker) |
| `nodes/<role>/<node>.yaml.j2`           | Per-node documents (addresses, BGP router ID, zone)                       |
| `nodes/<role>/<node>.schematic.yaml.j2` | Optional per-node schematic override                                      |
| `schematic.yaml.j2`                     | Shared [Image Factory](https://factory.talos.dev) schematic               |
| `mise.toml`                             | Tasks (`mise run //talos:...`)                                            |

## Rendering

`mise run //talos:render-config <node>` builds the final machine config in three layers:

```
talosctl machineconfig patch <(cluster.yaml.j2) \
    -p @<(controlplane.yaml.j2 | workers.yaml.j2) \
    -p @<(nodes/<role>/<node>.yaml.j2)
```

Each layer passes through `minijinja-cli` (strict Jinja templating; the schematic ID and the node name
arrive as `-D` defines) before `talosctl` merges them. `cluster.yaml.j2` and the role patch read their secrets
from a Talos secrets bundle (`talosctl gen secrets` format, e.g. `{{ certs.os.crt }}`) passed on
stdin. The hidden `//talos:secrets` task builds it by resolving `secrets.yaml` (the bundle's shape,
each leaf a `ref+bw://` reference) with `vals` through a local `bw serve`, unlocked on demand by
`//:bitwarden`. The bundle is not stored as one item because Bitwarden caps a note at 10,000
encrypted characters. Later patches strategically merge into
earlier ones: documents with the same kind/name are deep-merged, new documents are appended.

Two conventions keep the layers honest:

- **Directory placement is the single source of truth for a node's role.** The role patch is chosen
  by which `nodes/<role>/` directory contains the node file, and `machine.type` is set by the role
  patch, not the node file. A node cannot claim one role by filename and another by content.
- **Secrets never live in this repo.** `secrets.yaml` holds only references into Bitwarden. Only `render-config` (and `apply-node`) needs it; schematic and image tasks render
  without Bitwarden.

## Schematics

The schematic defines the Image Factory build (system extensions, kernel args). The hidden
`//talos:schematic-id` task POSTs it to the factory (failing loudly on a factory error) and gets back a content-addressed ID, which is templated into
the `UnattendedInstallConfig` installer image and used by `download-image` and `upgrade-node`.

Resolution is per node: `nodes/<role>/<node>.schematic.yaml.j2` wins when present, otherwise the
shared `schematic.yaml.j2` applies. Overrides are complete files, not deltas; they exist for nodes
whose hardware diverges from the fleet. No overrides exist today.

## Gotchas

- `machine.ca` merges as a cert+key **unit**: a patch supplying only `key` blanks `crt`. This is
  why `controlplane.yaml.j2` repeats the `crt` reference alongside the key.
- The secrets bundle stores certificates and keys base64-encoded (the v1alpha1 format), but the
  1.15 CA and service account documents (`EtcdCAConfig`, `KubeAPIServerCAConfig`,
  `KubeAggregatorCAConfig`, `KubeServiceAccountConfig`) take PEM. The YAML `!!binary` tag decodes
  the base64 when `talosctl` parses the patch.
- Rendering a worker before `workers.yaml.j2` and `nodes/workers/` exist fails loudly. Adding the
  first worker means creating `workers.yaml.j2` (with `machine: { type: worker }` and a
  `KubeAPIServerCAConfig` that lists the cluster CA certificate under `acceptedCAs`) plus
  `nodes/workers/<node>.yaml.j2`.

## Common tasks

```sh
mise run //talos:render-config <node>        # render a node's full machine config to stdout
mise run //talos:apply-node <node>           # render and apply (talosctl apply-config)
mise run //talos:upgrade-node <node>         # upgrade Talos using the node's schematic image
mise run //talos:upgrade-k8s <version>       # upgrade Kubernetes across the cluster
mise run //talos:download-image <version>    # fetch a nocloud ISO from the Image Factory
mise run //talos:gen-talosconfig             # rewrite talosconfig from the secrets bundle
mise run //talos:validate                    # render every node with a throwaway bundle and validate (CI)
mise run //bootstrap:gen-secrets             # write a new bundle into those fields (new cluster only)
```

Verify a refactor of these templates by diffing rendered output before and after, then confirming
`render-config <node> | talosctl -n <node> apply-config -f /dev/stdin --dry-run` reports
"No changes." on every node.
