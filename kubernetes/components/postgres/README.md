# Postgres

Per-app [CloudNativePG](https://cloudnative-pg.io/) `Cluster` via the **Barman Cloud plugin** (`barman-cloud.cloudnative-pg.io`) — a reusable Kustomize component in the same style as `components/dragonfly`. Each app that needs Postgres adds this component; it provisions an isolated single-node Cluster (with its own `ObjectStore`, `ScheduledBackup`, and S3 credentials) in the consumer namespace. No shared database.

> Adapted from [joryirving/home-ops](https://github.com/joryirving/home-ops) postgres component for this cluster's conventions (Flux, `miroir-slow-local`, QNAP S3).

## Substitution variables

Set in the consumer `Kustomization` `postBuild.substitute` (see [Consumer snippets](#consumer-kustomization-snippets)).

| Variable                | Required | Default  | Description                                                                                                                                                                                                                                                                                                         |
| ----------------------- | -------- | -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `APP`                   | **yes**  | —        | App name. The Cluster is `${APP}-pg` (see [Naming](#naming)); `${APP}` itself names the `ObjectStore`, the `ExternalSecret` (`${APP}-s3`) and the `barmanObjectName` (`${APP}`); the Barman `serverName` is `pg${CNPG_MAJOR}` and `destinationPath` is the per-app folder `s3://db-backups/cloudnative-pg/${APP}/`. |
| `CNPG_MAJOR`            | no       | `18`     | Postgres major. Picks the image from the `postgresql` `ClusterImageCatalog` (`kubernetes/apps/database/cloudnative-pg/catalog`) and sets the Barman `serverName` `pg${CNPG_MAJOR}`.                                                                                                                                 |
| `POSTGRES_USERNAME`     | no       | `${APP}` | Database and owner created on first `initdb`. Referenced as `${POSTGRES_USERNAME:=${APP}}` so omitting it falls back to `APP`.                                                                                                                                                                                      |
| `POSTGRES_STORAGE_SIZE` | no       | `5Gi`    | PVC size for the Cluster (`spec.storage.size`). Override per app as needed. Storage class is fixed to `miroir-slow-local` (single-node).                                                                                                                                                                            |
| `POSTGRES_MEMORY`       | no       | `256`    | Memory request for the Cluster in megabytes (`spec.resources.requests.memory`). Bare number only — `Mi` is appended in `cluster.yaml`; do not include a unit (e.g. `512` not `512Mi`).                                                                                                                              |
| `POSTGRES_APP_NAME`     | no       | `${APP}` | `app.kubernetes.io/name` of the consumer pods allowed to reach :5432 (component CNP ingress). Set when the app's pod label differs from `APP`.                                                                                                                                                                      |

All other values are fixed for this homelab: single instance (`instances: 1`, `enablePDB: false`, `podAntiAffinityType: required` is best-effort on one node), image from the `postgresql` `ClusterImageCatalog` (see `CNPG_MAJOR`), QNAP S3 endpoint `http://qnap.internal:9000`.

## Naming

The `Cluster` is named `${APP}-pg`, not `${APP}`. CNPG names its `ServiceAccount`, `Role` and `RoleBinding` after the Cluster (only the ServiceAccount is configurable), and app charts create RBAC named after the release — usually `${APP}` too (app-template's default ServiceAccount, authentik's outpost Role). Sharing those names lets CNPG overwrite the app's RBAC. Everything CNPG derives from the Cluster name follows it: Secret `${APP}-pg-app`, Service `${APP}-pg-rw`, pod label `cnpg.io/cluster: ${APP}-pg`, PVC/pods `${APP}-pg-1`. The other component objects (`ObjectStore`, `ScheduledBackup`, `ExternalSecret`, CNP, PodMonitor) keep `${APP}`; the Barman `serverName` is `pg${CNPG_MAJOR}`.

## Component files

| File                                             | Kind                                        | Description                                                                                                                                                                                                                                                                                                                                                                                                                     |
| ------------------------------------------------ | ------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [`cluster.yaml`](./cluster.yaml)                 | `Cluster` (`postgresql.cnpg.io/v1`)         | Single-node CNPG Cluster `name: ${APP}-pg`, `storageClass: miroir-slow-local`, `imageCatalogRef` → `ClusterImageCatalog` `postgresql`, `major: ${CNPG_MAJOR:=18}`. Plugin `barman-cloud.cloudnative-pg.io` with `barmanObjectName: ${APP}` / `serverName: pg${CNPG_MAJOR:=18}` for both WAL archiving and restore. `annotations: cnpg.io/skipEmptyWalArchiveCheck: "enabled"` lets a fresh recovery Cluster start without WALs. |
| [`objectstore.yaml`](./objectstore.yaml)         | `ObjectStore` (`barmancloud.cnpg.io/v1`)    | Per-app S3 store `name: ${APP}`. `destinationPath: s3://db-backups/cloudnative-pg/${APP}/` (one folder per app; objects land under `cloudnative-pg/<app>/pg<major>/`), `endpointURL: http://qnap.internal:9000`, `retentionPolicy: 30d`, zstd compression (data and WAL), `maxParallel: 4`. Credentials from Secret `${APP}-s3` (`MINIO_ACCESS_KEY` / `MINIO_SECRET_KEY`). Sidecar requests `50m` / limits `300Mi`.             |
| [`scheduledbackup.yaml`](./scheduledbackup.yaml) | `ScheduledBackup` (`postgresql.cnpg.io/v1`) | `name: ${APP}-daily`, `schedule: "@daily"`, `immediate: true`, `method: plugin`, `pluginConfiguration.name: barman-cloud.cloudnative-pg.io`. Creates daily base backups and drives WAL archiving via the plugin.                                                                                                                                                                                                                |
| [`externalsecret.yaml`](./externalsecret.yaml)   | `ExternalSecret` (`external-secrets.io/v1`) | `name: ${APP}-s3` → `ClusterSecretStore/bitwarden-secretsmanager`, `key: cloudnative-pg` (shared Bitwarden item). Syncs `MINIO_ACCESS_KEY` and `MINIO_SECRET_KEY` into Secret `${APP}-s3` in the consumer namespace. One secret per app namespace; no cross-namespace sharing.                                                                                                                                                  |
| [`networkpolicy.yaml`](./networkpolicy.yaml)     | `CiliumNetworkPolicy` (`cilium.io/v2`)      | `name: ${APP}-postgres`, selects `cnpg.io/cluster: ${APP}-pg`. Ingress :5432 from same-namespace consumer pods (`app.kubernetes.io/name: ${POSTGRES_APP_NAME:=${APP}}`) and cluster peers, :5432/:8000 from the `cloudnative-pg` operator (`database`), :9187 from vmagent (`observability`). Egress :9000 to QNAP MinIO (`10.0.25.25/32`).                                                                                     |
| [`podmonitor.yaml`](./podmonitor.yaml)           | `PodMonitor` (`monitoring.coreos.com/v1`)   | `name: ${APP}-postgres`, scrapes the `metrics` port of `cnpg.io/cluster: ${APP}-pg` pods.                                                                                                                                                                                                                                                                                                                                       |

**Fail-closed namespaces only.** The CNP declares egress to MinIO only and relies on the namespace `default-deny` CNP (see `AGENTS.md` › Fail-closed namespaces) for DNS and kube-API egress. In an open namespace it would isolate the CNPG pods without those routes and break the instance manager — consume the component only from fail-closed namespaces (or extend the CNP first). Consumers still declare their own egress to `${APP}-pg-rw:5432` in their app CNP.

## Bootstrap behavior

Default bootstrap is **recovery from S3** so rebuilt Clusters restore from the latest backup:

```yaml
# cluster.yaml (default)
metadata:
    annotations:
        cnpg.io/skipEmptyWalArchiveCheck: "enabled" # allows first boot with empty WAL archive
spec:
    bootstrap:
        recovery:
            source: ${APP}-backup
            database: ${POSTGRES_USERNAME:=${APP}} # must match the initdb-created DB name
            owner: ${POSTGRES_USERNAME:=${APP}} # must match the initdb owner
    externalClusters:
        - name: ${APP}-backup
          plugin:
              enabled: true
              isWALArchiver: true
              name: barman-cloud.cloudnative-pg.io
              parameters:
                  barmanObjectName: ${APP}
                  serverName: pg${CNPG_MAJOR:=18} # one serverName per major (pg_upgrade restarts the timeline at 1)
                  # destinationPath is s3://db-backups/cloudnative-pg/${APP}/ (per app), set in ObjectStore
```

- `serverName: pg${CNPG_MAJOR}` — Barman server name; each major archives to its own serverName because `pg_upgrade` restarts the timeline at 1.
- `s3://db-backups/cloudnative-pg/${APP}/` — one folder per app on QNAP MinIO (`http://qnap.internal:9000`), retention `30d`; objects land under `cloudnative-pg/<app>/pg<major>/`.
- `skipEmptyWalArchiveCheck: "enabled"` — recovery succeeds even when the WAL archive is still empty (fresh namespace).

### Net-new cluster (empty backup set)

On the very first deploy there is no backup for `serverName` `pg${CNPG_MAJOR}` under `s3://db-backups/cloudnative-pg/${APP}/`, so recovery would fail. Add a **temporary** label to the consumer `Kustomization` to swap bootstrap to `initdb`; remove it after the first backup lands. The root `flux-system` Kustomization watches for this label and appends the `components/postgres/initdb` component.

```yaml
# kubernetes/apps/<ns>/<app>/ks.yaml — TEMPORARY label, remove after first backup
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
    name: <app>-db
    labels:
        components.postgres/enabled: "true"
        components.postgres/cnpg: init # TEMPORARY net-new bootstrap — remove after first backup lands (mise run //kubernetes:pg-initial-backup <ns> <app>-pg); recovery is the default once a backup exists
spec:
    components: [] # existing entries like ../../../../components/kopiur/backup are fine — root patch appends ../../../../components/postgres
    # ... dependsOn, healthCheckExprs, postBuild ...
```

Label `components.postgres/cnpg=init` makes the root patch (labelSelector `components.postgres/cnpg=init` on `kind: Kustomization`) append `../../../../components/postgres/initdb` to `spec.components`. The component:

- replaces `bootstrap` with `initdb` (database and owner `${POSTGRES_USERNAME:=${APP}}`, defaults to `APP`);
- removes `externalClusters`;
- removes the `cnpg.io/skipEmptyWalArchiveCheck` annotation, so a cluster rebuilt with the label still set cannot archive over existing backups;
- ships PrometheusRule `${APP}-postgres-initdb` with alert `PostgresInitdbBootstrap` (warning, `for: 1h`), which fires once `barman_cloud_cloudnative_pg_io_last_available_backup_timestamp` exists for pods `${APP}-pg-N` while the label is still set.

> **⚠️ WARNING — MUST remove label after first backup:** This label **MUST** be removed after the first successful base backup (`mise run //kubernetes:pg-initial-backup <ns> <app>-pg` + verify `Backup` `Completed`); leaving it means a future full recreate (Cluster CR + PVCs deleted) would bootstrap an **EMPTY** database via `initdb` instead of recovering from Barman.

**Check before removing the label — `kubectl get backup -n <ns>` must show `Completed`:**

```bash
kubectl get backup -n <ns>
# NAME                         CLUSTER              PHASE       ...
# pstream-backend-pg-initial   pstream-backend-pg   Completed
```

When `PHASE` is `Completed`, delete the `labels: {components.postgres/cnpg: init}` entry (and the TEMPORARY comment), commit, and Flux will reconcile. Future rebuilds use `recovery` automatically.

Real example: `kubernetes/apps/default/pstream/ks.yaml` (`pstream-backend` Kustomization) carried this label until its first backup landed (since removed — recovery is the default).

### Label precondition (per-consumer)

Labels that append via JSON6902 `op: add` with `path: /spec/components/-`, `/spec/dependsOn/-` or `/spec/healthCheckExprs/-` require the labeled `Kustomization` to carry each required field as a list (empty `[]` allowed) — per-consumer scoping (only the adopting KS needs it). `components.postgres/cnpg=init` appends to `spec.components` (no longer to `spec.patches`), which the `enabled` label already requires as a list. Enforced at PR time by the CI `flate test` (a missing list fails the rendered build), registry-driven from `kubernetes/apps/flux-system/flux-operator/instance/helmrelease.yaml` (FluxInstance `kustomize.patches`).

### Label adoption

Consumers set label `components.postgres/enabled=true` with `spec.components` as a list (empty `[]` or existing entries like `kopiur/backup` — patch appends), `spec.dependsOn` containing the manual `external-secrets-store` (`external-secrets`) entry (every consumer ships its own `externalsecret.yaml`) plus any app-specific deps, and `spec.healthCheckExprs: []`; the root `flux-system` Kustomization injects `../../../../components/postgres` via a JSON6902 `add` to `/spec/components/-` selected by `components.postgres/enabled=true`, and also injects `dependsOn` entries for `external-secrets-store` (`external-secrets`) FIRST, then `barman-cloud` (`database`), `cloudnative-pg` (`database`) and `cloudnative-pg-catalog` (`database`), and a `healthCheckExprs` entry for `Cluster` readiness (`status.conditions.filter(e, e.type == 'Ready').all(e, e.status == 'True')` with `failed: status.conditions.filter(e, e.type == 'Ready').all(e, e.status == 'False')`). The manual `external-secrets-store` entry is kept — every labelled consumer ships its own `externalsecret.yaml`, so the rendered list intentionally contains `external-secrets-store` twice (manual + injected); Flux tolerates the duplicate as a redundant Ready check. Consumers keep an explicit `healthCheckExprs: []` placeholder (the root JSON6902 `append` needs the list to exist).

## vchord

Label `components.postgres/vchord: "true"` makes the root patch append `../../../../components/postgres/vchord` to `spec.components`. The component adds `postgresql.extensions: [{name: vchord}]` and `shared_preload_libraries: [vchord]` to the Cluster. The extension image comes from the `ClusterImageCatalog` entry for the chosen `CNPG_MAJOR`; only major 19 lists vchord, so set `CNPG_MAJOR: "19"` in `postBuild.substitute`. Create the extension in the database with a CNPG `Database` CR (`extensions: [{name: vchord}]`).

## Usage

### Consumer Kustomization

```yaml
# kubernetes/apps/<ns>/<app>/ks.yaml
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
    name: <app>-db
    labels:
        components.postgres/enabled: "true"
spec:
    components: [] # existing entries like ../../../../components/kopiur/backup are fine — root patch appends ../../../../components/postgres
    dependsOn:
        - name: external-secrets-store
          namespace: external-secrets # app ships own externalsecret.yaml — keep manual entry; root patch adds second copy first (intentional duplicate, Flux tolerates)
        # add app-specific deps here as needed
    healthCheckExprs: [] # placeholder — root patch injects CNPG Cluster readiness check
    interval: 1h
    path: ./kubernetes/apps/<ns>/<app>/db
    postBuild:
        substitute:
            APP: <app> # required
            POSTGRES_STORAGE_SIZE: 5Gi # optional, default 5Gi
            # POSTGRES_USERNAME defaults to ${APP} — set only if different
    prune: true
    sourceRef:
        kind: ExternalArtifact
        name: <app> # the app directory name (artifact lives in the app's namespace)
```

### Just command — trigger an immediate base backup

After the Cluster is `Healthy`, create the first backup (or any on-demand backup):

```bash
mise run //kubernetes:pg-initial-backup <ns> <app>-pg
# e.g. mise run //kubernetes:pg-initial-backup default pstream-backend-pg
```

This applies a `Backup` CR (`<cluster>-initial`, i.e. `<app>-pg-initial`, `method: plugin`, `pluginConfiguration.name: barman-cloud.cloudnative-pg.io`) in namespace `<ns>`:

```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Backup
metadata:
    name: pstream-backend-pg-initial
spec:
    cluster:
        name: pstream-backend-pg
    method: plugin
    pluginConfiguration:
        name: barman-cloud.cloudnative-pg.io
```

The task takes `<ns> <cluster>` (component clusters: `<app>-pg`), the same argument order as `mise run //kubernetes:apply-ks` / `browse-pvc`.

## Backups

- **Schedule:** `ScheduledBackup` `${APP}-daily` with `schedule: "@daily"` and `immediate: true` — first backup runs shortly after the ScheduledBackup is created, then daily at midnight. `immediate` fires only once per ScheduledBackup (while `status.lastCheckTime` is empty): after a Cluster recreate that keeps the ScheduledBackup, run `mise run //kubernetes:pg-initial-backup <ns> <app>-pg` for a base backup on the new timeline.
- **Method:** `plugin` via `barman-cloud.cloudnative-pg.io` (Barman Cloud plugin). Both base backups and WAL archiving go through the same `ObjectStore`.
- **WAL archiving:** continuous via the plugin sidecar (`isWALArchiver: true`, `maxParallel: 4`, zstd). Enables PITR within the retention window.
- **Retention:** `30d` (`retentionPolicy: 30d` on the `ObjectStore`; `ScheduledBackup` uses `backupOwnerReference: self` so Backups are owned by (and pruned with) the ScheduledBackup, not the Cluster).
- **Changing the destination or `serverName` (or `CNPG_MAJOR`) on a running cluster:** the cluster keeps running and archives WAL to the new location, but that location has no base backup yet, so a rebuild cannot recover from it and `PostgresBackupTooOld` fires within about an hour (the plugin reports the missing backup as timestamp 0). Run `mise run //kubernetes:pg-initial-backup <ns> <app>-pg` right after the change rolls out.
- **Bucket:** `db-backups` has object lock (governance, 30 days) and versioning, so barman's deletions only add delete markers until the lock runs out; an ILM rule then expires the old versions (`terraform/minio/configuration/10-buckets.tf`). Backups from before the move are in the legacy `backups` bucket, which can be removed once `db-backups` holds 30 days.
- **Backend:** QNAP MinIO at `http://qnap.internal:9000` (`s3://db-backups/cloudnative-pg/${APP}/`, one folder per app; each major archives to its own `serverName` `pg${CNPG_MAJOR}`), credentials from Bitwarden item `cloudnative-pg` via `${APP}-s3`.
- **Alerts:** `PostgresWALArchivingFailing` and `PostgresBackupTooOld` (both critical; the latter fires with no base backup in 36h) live in `kubernetes/apps/database/cloudnative-pg/barman-cloud/prometheusrule.yaml`.
- **Before a planned rebuild:** run `kubectl cnpg psql <app>-pg -n <ns> -- -c 'select pg_switch_wal();'` and then `mise run //kubernetes:pg-initial-backup <ns> <app>-pg`, so the latest WAL and a fresh base backup are in the ObjectStore before the Cluster/PVC is deleted.
- **On-demand:** `mise run //kubernetes:pg-initial-backup <ns> <app>-pg` or `kubectl apply` a `Backup` CR as above. Check `kubectl get backup -n <ns>` and `kubectl cnpg status <app>-pg -n <ns>`.

## Connecting

CNPG creates a Secret `<cluster>-app` (here `${APP}-pg-app`) in the Cluster namespace with connection credentials. Keys:

| Key        | Value                                                                 |
| ---------- | --------------------------------------------------------------------- |
| `uri`      | `postgresql://<user>:<password>@<host>:5432/<dbname>?sslmode=require` |
| `jdbc-uri` | JDBC variant                                                          |
| `username` | `${POSTGRES_USERNAME:=${APP}}`                                        |
| `password` | generated, managed by CNPG                                            |
| `host`     | `${APP}-pg-rw.<ns>.svc.cluster.local` (read-write service)            |
| `port`     | `5432`                                                                |
| `dbname`   | `${POSTGRES_USERNAME:=${APP}}`                                        |
| `pgpass`   | libpq pgpass line                                                     |

Consume via `secretKeyRef` (never hardcode):

```yaml
env:
    - name: DATABASE_URL
      valueFrom:
          secretKeyRef:
              name: ${APP}-pg-app # e.g. pstream-backend-pg-app
              key: uri
    # or split fields:
    - name: PGHOST
      valueFrom:
          secretKeyRef:
              name: ${APP}-pg-app
              key: host
```

When possible use `{{ .Release.Name }}-pg-app` instead of `${APP}-pg-app`.

Services managed by CNPG (in the Cluster namespace):

- `${APP}-pg-rw` — read-write (primary) — use this for app connections.
- `${APP}-pg-ro` / `${APP}-pg-r` — disabled in this component (`disabledDefaultServices: ["r","ro"]`); re-enable in `cluster.yaml` if you need read-only.

````

## Optional Pooler (not shipped by default)

This component does **not** ship a `Pooler` — most single-Cluster consumers don't need one. If you need transaction pooling (e.g. `authentik` at scale), paste this alongside the Cluster — it is **not** included by the component:

```yaml
# kubernetes/apps/<ns>/<app>/pooler.yaml — OPTIONAL, not shipped by default
# Uncomment and adjust for apps that need PgBouncer transaction pooling.
# Apply manually or add to your app's kustomization resources; not part of components/postgres.
---
# yaml-language-server: $schema=https://k8s-schemas.home-operations.com/postgresql.cnpg.io/pooler_v1.json
apiVersion: postgresql.cnpg.io/v1
kind: Pooler
metadata:
    name: ${APP}-pooler
spec:
    cluster:
        name: ${APP}-pg
    instances: 2
    type: rw
    pgbouncer:
        poolMode: transaction
        parameters:
            max_client_conn: "1000"
            default_pool_size: "20"
            reserve_pool_size: "5"
            reserve_pool_timeout: "5"
            max_db_connections: "40"
````

Point apps at `<app>-pooler-rw.<ns>.svc.cluster.local:5432` when using the pooler. Keep `instances: 1` on this single-node cluster unless you have tested HA.

## Consumer Kustomization snippets

### `dependsOn` (label-injected operators)

Consumers declare the manual `external-secrets-store` (`external-secrets`) entry (every consumer ships its own `externalsecret.yaml`) plus any app-specific deps in `spec.dependsOn`; the root `flux-system` Kustomization (label `components.postgres/enabled=true`) injects `external-secrets-store` (`external-secrets`) first, then `barman-cloud`, `cloudnative-pg` and `cloudnative-pg-catalog` (all `database`) via JSON6902 (intentional duplicate — Flux tolerates the redundant Ready check):

```yaml
# kubernetes/apps/<ns>/<app>/ks.yaml — what you write
spec:
    dependsOn:
        - name: external-secrets-store
          namespace: external-secrets # app ships own externalsecret.yaml — keep; root patch adds second copy
        # add app-specific deps here as needed
```

Effective rendered `dependsOn` after the root patch (manual + injected):

```yaml
spec:
    dependsOn:
        - name: external-secrets-store
          namespace: external-secrets # manual — app's own externalsecret.yaml
        - name: external-secrets-store
          namespace: external-secrets # injected — root patch (FIRST)
        - name: barman-cloud
          namespace: database # injected
        - name: cloudnative-pg
          namespace: database # injected
        - name: cloudnative-pg-catalog
          namespace: database # injected
```

### `healthCheckExprs` (label-injected)

Consumers keep an explicit `healthCheckExprs: []` placeholder; the root patch injects the CNPG `Cluster` readiness check:

```yaml
# kubernetes/apps/<ns>/<app>/ks.yaml — what you write
spec:
    healthCheckExprs: []
```

Effective rendered entry after the root patch:

```yaml
spec:
    healthCheckExprs:
        - apiVersion: postgresql.cnpg.io/v1
          kind: Cluster
          failed: "status.conditions.filter(e, e.type == 'Ready').all(e, e.status == 'False')"
          current: "status.conditions.filter(e, e.type == 'Ready').all(e, e.status == 'True')"
```

This mirrors the CNPG `Cluster` Ready condition. A `healthCheckExprs` entry only applies to objects Flux health-checks, so the same label patch also sets `spec.wait: true`: the Kustomization is Ready only once every applied object, including the `Cluster`, is healthy, and dependants wait for the database.

## Verification checklist

After wiring a new consumer (or after changing CNP / ObjectStore):

1. **Render locally** (flate, allow missing secrets):

    ```bash
    mise run //kubernetes:render-local-ks <ns> <ks>
    # e.g. mise run //kubernetes:render-local-ks default pstream-backend
    ```

    Confirm rendered `Cluster` is named `<app>-pg` and has `bootstrap.recovery.source: <app>-backup`, `serverName: pg<major>`, `barmanObjectName: <app>`, `size: <POSTGRES_STORAGE_SIZE>`, and `ObjectStore` `destinationPath: s3://db-backups/cloudnative-pg/<app>/`.

2. **Hubble drops — zero policy denies:**

    ```bash
    mise run //kubernetes:hubble-drops <ns>
    # or bounded capture:
    mise run //kubernetes:hubble-capture <ns> 60
    ```

    Expect `0` `POLICY_DENIED` flows from the Cluster pods. If you added a `patches` bootstrap override, this is also when you'd catch a mis-patched Cluster.

3. **CNPG status:**

    ```bash
    kubectl -n <ns> get cluster <app>-pg -o wide
    kubectl -n <ns> cnpg status <app>-pg   # or kubectl cnpg status <app>-pg -n <ns>
    ```

    `phase: Cluster in healthy state`, `instances: 1`, image matching the `postgresql` catalog entry for `CNPG_MAJOR`.

4. **Backup CR:**

    ```bash
    mise run //kubernetes:pg-initial-backup <ns> <app>-pg
    kubectl -n <ns> get backup -o wide
    kubectl -n <ns> get scheduledbackup <app>-daily -o yaml
    kubectl -n <ns> get objectstore <app> -o yaml
    ```

    `Backup` should reach `Completed`; `ObjectStore` `status` shows last backup; S3 folder `s3://db-backups/cloudnative-pg/<app>/pg<major>/` contains the backup on QNAP (`http://qnap.internal:9000`).

5. **Secret & service:**

    ```bash
    kubectl -n <ns> get secret <app>-pg-app -o jsonpath='{.data}' | jq
    kubectl -n <ns> get svc <app>-pg-rw -o wide
    ```

6. **Remove temporary label** (if you used net-new `initdb`): delete the `labels: {components.postgres/cnpg: init}` entry (and TEMPORARY comment) from the consumer `ks.yaml`, commit, and re-run `mise run //kubernetes:render-local-ks <ns> <ks>` to confirm `bootstrap.recovery` is back before pushing.
