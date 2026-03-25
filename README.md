# mlops-platform-gitops

> GitOps monorepo for the MLOps platform.
> **Git is the single source of truth. If it's not here, it doesn't run.**

---

## 4-Layer Architecture

```
┌─────────────────────────────────────────────────────────────────────────┐
│  LAYER 0 — clusters/          WHERE things run (bootstrap)              │
│  "Point PipeCD at this repo to manage the whole cluster"                │
├─────────────────────────────────────────────────────────────────────────┤
│  LAYER 1 — infrastructure/    HOW the cluster is set up                 │
│  namespaces · cert-manager · ingress-nginx · external-secrets           │
│  Owner: Platform/SRE team  ·  Changes: rarely                          │
├─────────────────────────────────────────────────────────────────────────┤
│  LAYER 2 — platform/          SHARED services all ML teams use          │
│  MLflow · MinIO · Prometheus + Grafana                                  │
│  Owner: Platform/MLOps team  ·  Changes: on tool upgrades              │
├─────────────────────────────────────────────────────────────────────────┤
│  LAYER 3 — apps/              ML model deployments                      │
│  house-price-predictor · churn-predictor · ...                          │
│  Owner: ML Engineering teams  ·  Changes: on every PR                  │
└─────────────────────────────────────────────────────────────────────────┘
```

---

## Adding a New ML Model (self-service — no Platform team needed)

```bash
# 1. Copy the 5-file template
cp -r apps/_template apps/your-model-name

# 2. Edit the 4 required fields in values.yaml
#    app.name, image.repository, mlflow.modelName
vim apps/your-model-name/values.yaml

# 3. Set hostnames
vim apps/your-model-name/values-staging.yaml     # ingress.host
vim apps/your-model-name/values-production.yaml  # ingress.host

# 4. Commit and push
git add apps/your-model-name
git commit -m "feat: add your-model-name"
git push
# PipeCD deploys automatically
```

---

## Bootstrap a New Environment from Scratch

```bash
# Destroy + recreate staging (GitOps superpower)
kubectl delete namespace mlops-staging mlops-platform infra-system pipecd-system
./scripts/bootstrap-cluster.sh staging

# New cluster (e.g., disaster recovery)
export KUBECONFIG=/path/to/new-cluster.kubeconfig
./scripts/bootstrap-cluster.sh production
```

---

## Ownership Model

| Directory | Owner | Change frequency |
|---|---|---|
| `clusters/` | Platform/SRE | Rarely (new cluster only) |
| `infrastructure/` | Platform/SRE | Rarely (tool upgrades) |
| `platform/` | Platform/MLOps | Occasionally (MLflow/MinIO upgrades) |
| `apps/_chart/` | Platform/MLOps | Rarely (shared chart changes) |
| `apps/<model>/` | ML Engineering | Frequently (every model PR) |

---

## Key Design Decisions

| Decision | Reason |
|---|---|
| **Monorepo** | Single PR traces code change + deploy change together |
| **PostgreSQL for MLflow** | File-based `/mlruns` lost on pod restart (pods are ephemeral) |
| **MinIO for artifacts** | S3-compatible, runs in-cluster, swap for AWS S3 in prod with 1 env var change |
| **External Secrets** | Zero secret values in Git — secrets live in AWS Secrets Manager |
| **Shared Helm chart** | Bug fixed once in `_chart/` → all models fixed automatically |
| **`_template/` folder** | New model = copy 5 files, fill 4 fields. No Platform team needed. |
| **4-layer structure** | Each layer has a different owner and change cadence |

See `GITOPS_DESIGN.md` for full rationale and trade-offs.
