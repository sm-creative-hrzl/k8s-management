# k8s-management

GitOps application repository managed by **ArgoCD**. Every `apps/<app-name>/values.yaml` file is automatically discovered by an ArgoCD `ApplicationSet` and deployed using the shared, cluster-specific Helm chart in `charts/app`.

## Repository Layout

```text
.
├── argocd/
│   ├── project.yaml                # ArgoCD AppProject ("apps")
│   └── applicationset.yaml         # Auto-discovers apps/*/values.yaml
├── charts/
│   └── app/                        # Reusable cluster Helm chart (Deployment, Service, Ingress, HPA, PDB, PVC, Jobs, CronJobs)
├── cluster/
│   └── values-cluster.yaml         # Cluster-wide defaults (domain, Ingress class, cert-manager, external-dns, pull secrets)
├── templates/
│   └── app-values.template.yaml    # Starter template for onboarding a new app
├── examples/
│   └── example-app/values.yaml     # Full-featured reference example (validated in CI, not deployed)
├── scripts/
│   └── new-app.sh                  # Helper script to scaffold apps/<app-name>/values.yaml
├── apps/                           # Active applications automatically deployed by ArgoCD
│   ├── voting-vote/values.yaml     # Test deployment: example-voting-app-vote (vote.<baseDomain>)
│   ├── voting-result/values.yaml   # Test deployment: example-voting-app-result (result.<baseDomain>)
│   ├── voting-worker/values.yaml   # Test deployment: example-voting-app-worker
│   ├── voting-redis/values.yaml    # Test deployment: backing Redis queue
│   └── voting-db/values.yaml       # Test deployment: backing PostgreSQL DB
└── .github/workflows/
    └── validate.yaml               # CI: helm lint + helm template + kubeconform on every PR/push
```

---

## One-Time Cluster Setup

1. **Configure cluster defaults** in [`cluster/values-cluster.yaml`](cluster/values-cluster.yaml):
   - `cluster.baseDomain` (e.g. `mydomain.com`)
   - `cluster.ingress.className` (`nginx` or `traefik`)
   - `cluster.certManager.clusterIssuer` (e.g. `letsencrypt-prod`)
   - `cluster.externalDns` (`enabled`, `ttl`, `target`, extra annotations)
   - `cluster.registry.imagePullSecrets` (e.g. `ghcr-credentials`)
   - `cluster.storage.defaultClassName` (optional)

2. **Bootstrap ArgoCD** (either apply directly or include `argocd/` from your Kubernetes infrastructure repo):
   ```bash
   kubectl apply -f argocd/project.yaml
   kubectl apply -f argocd/applicationset.yaml
   ```

> **Note:** If this repository is private, ensure ArgoCD has repository credentials configured for `https://github.com/sm-creative-hrzl/k8s-management.git`.

---

## Included Test Deployment (`example-voting-app`)

The repository ships with a ready-to-sync test stack using the 3 GHCR images from [`dockersamples/example-voting-app`](https://github.com/orgs/dockersamples/packages?repo_name=example-voting-app) plus its Redis & PostgreSQL dependencies, all sharing the `voting-app` namespace via `argocd.namespace: voting-app`:

| ArgoCD App | Image | Service / URL |
|---|---|---|
| `voting-vote` | `ghcr.io/dockersamples/example-voting-app-vote:after` | `https://vote.<cluster.baseDomain>` |
| `voting-result` | `ghcr.io/dockersamples/example-voting-app-result:latest` | `https://result.<cluster.baseDomain>` |
| `voting-worker` | `ghcr.io/dockersamples/example-voting-app-worker:latest` | Background worker (no Service/Ingress) |
| `voting-redis` | `redis:7-alpine` | Internal `redis:6379` |
| `voting-db` | `postgres:15-alpine` | Internal `db:5432` |

To remove the test deployment later, delete the five `apps/voting-*` folders and push; ArgoCD will prune them automatically.

---

## Managing Applications

### 1. Onboard a New App

Scaffold a new app from the template:

```bash
./scripts/new-app.sh billing-api
```

Or copy [`templates/app-values.template.yaml`](templates/app-values.template.yaml) to `apps/<app-name>/values.yaml`.

A minimal production app only needs ~15 lines:

```yaml
image:
  repository: ghcr.io/sm-creative-hrzl/billing-api
  tag: "1.0.0"

service:
  targetPort: 8080

ingress:
  enabled: true
  subdomain: billing      # -> billing.<cluster.baseDomain> with TLS + external-dns

envFromSecrets:
  - billing-api-secrets   # Created by SealedSecrets in namespace "billing-api"

probes:
  path: /healthz
```

By default each app deploys into its own namespace matching its folder name (`billing-api`). To group multiple services into a shared namespace (like `voting-app`), set `argocd.namespace` in each app's `values.yaml`.

### 2. Release / Update an App Version

Edit `image.tag` (or `image.digest`) in `apps/<app-name>/values.yaml`, commit, and push:

```yaml
image:
  repository: ghcr.io/sm-creative-hrzl/billing-api
  tag: "1.0.1"
```

If `migration.enabled: true` is configured, ArgoCD runs the migration `Job` as a `PreSync` hook before rolling out the updated `Deployment`.

### 3. Temporarily Disable or Remove an App

- **Disable (keep config in Git):** Rename `apps/<app-name>/values.yaml` to `values.disabled.yaml` (or move the folder to `examples/`).
- **Remove completely:** Delete `apps/<app-name>/` and push. ArgoCD prunes the Application resources automatically (PVCs with `retain: true` are preserved).

---

## Secrets (Sealed Secrets)

SealedSecret manifests live in your separate Kubernetes infrastructure repository and decrypt into normal Kubernetes `Secret` objects inside each app's namespace.

Reference them from `apps/<app-name>/values.yaml` in three ways:

```yaml
# 1. Inject all keys of a Secret as environment variables
envFromSecrets:
  - my-app-secrets

# 2. Inject specific keys as named environment variables
secretEnv:
  - name: DATABASE_URL
    secretName: my-app-db
    key: url

# 3. Mount a Secret as files
secretVolumes:
  - name: certs
    secretName: my-app-certs
    mountPath: /etc/certs
```

---

## Local Preview & Validation

Preview the rendered Kubernetes manifests for any app before pushing:

```bash
helm lint charts/app \
  -f cluster/values-cluster.yaml \
  -f apps/voting-vote/values.yaml

helm template voting-vote charts/app \
  --namespace voting-app \
  -f cluster/values-cluster.yaml \
  -f apps/voting-vote/values.yaml
```
