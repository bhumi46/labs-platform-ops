# mlops-platform-gitops — Complete Flow Diagram

---

## Diagram 1: Full System — From Code to Production

```mermaid
flowchart TD
    subgraph DEV["👨‍💻 Developer"]
        CODE[Edit model code\nor params.yaml]
        PR[Open Pull Request]
    end

    subgraph MODEL_REPO["📦 house-price-predictor repo"]
        direction TB
        CI_LINT[lint + test]
        CI_TRAIN[dvc repro\ntrain + evaluate]
        CI_DOCKER[docker build\n+ push to ghcr.io]
        CI_GITOPS[update image tag\nin GitOps repo]
        CI_LINT --> CI_TRAIN --> CI_DOCKER --> CI_GITOPS
    end

    subgraph GITOPS_REPO["🗂️ mlops-platform-gitops repo\n(this repo — Git = source of truth)"]
        direction TB

        subgraph L0["Layer 0 — clusters/"]
            CLUSTER_S[staging/\ninfra + platform + apps\npipecd configs]
            CLUSTER_P[production/\ninfra + platform + apps\npipecd configs]
        end

        subgraph L1["Layer 1 — infrastructure/"]
            NS[namespaces/]
            CERT[cert-manager/]
            INGRESS[ingress-nginx/]
            ESO[external-secrets/\nClusterSecretStore\n→ Vault]
        end

        subgraph L2["Layer 2 — platform/"]
            VAULT[vault/\nSecret Store]
            MLFLOW_CFG[mlflow/\nvalues.yaml]
            MINIO_CFG[minio/\nvalues.yaml]
            MON_CFG[monitoring/\nvalues.yaml]
        end

        subgraph L3["Layer 3 — apps/"]
            CHART[_chart/ml-model/\nshared Helm chart]
            APP_VAL[house-price-predictor/\nvalues-staging.yaml\nnewTag: sha-abc ← auto-updated]
        end
    end

    subgraph PIPECD["🔄 PipeCD"]
        PIPED_S[Piped Agent\nStaging Cluster\npolls Git every ~1 min]
        PIPED_P[Piped Agent\nProduction Cluster]
    end

    subgraph K8S_S["☸️ Kubernetes — Staging"]
        direction TB
        VAULT_POD[Vault Pod\nstores secrets]
        ESO_POD[ESO Pod\nfetches secrets from Vault]
        K8S_SECRET[K8s Secret\nmlflow-db-credentials\ncreated by ESO]
        MLFLOW_POD[MLflow Pod\nreads DB secret from K8s Secret]
        MINIO_POD[MinIO Pod\nartifact storage]
        MODEL_POD[house-price-predictor Pod\nimage: sha-abc\nloads model from MLflow]
        VAULT_POD --> ESO_POD --> K8S_SECRET --> MLFLOW_POD
        MLFLOW_POD --> MODEL_POD
        MINIO_POD --> MLFLOW_POD
    end

    subgraph K8S_P["☸️ Kubernetes — Production"]
        CANARY[Canary 20%\nnew version]
        APPROVAL{Manual Approval\nPipeCD UI}
        FULL[Full Rollout 100%]
        CANARY --> APPROVAL --> FULL
    end

    CODE --> PR --> CI_LINT
    CI_GITOPS -->|git commit: update sha| APP_VAL

    APP_VAL -->|Piped polls, sees new commit| PIPED_S
    PIPED_S -->|helm template + kubectl apply| K8S_S

    APP_VAL -->|merge to main triggers| PIPED_P
    PIPED_P --> CANARY
```

---

## Diagram 2: Secret Flow (Vault + ESO) — Cloud Agnostic

```mermaid
flowchart LR
    subgraph GIT["🗂️ Git (zero secret values)"]
        CSS["ClusterSecretStore\nprovider: vault\nserver: vault:8200"]
        ES1["ExternalSecret\nmlflow-db-credentials\nref: vault/mlops/mlflow-db"]
        ES2["ExternalSecret\nminio-credentials\nref: vault/mlops/minio"]
    end

    subgraph VAULT["🔐 HashiCorp Vault\n(runs in cluster or external)"]
        V1["secret/mlops/mlflow-db\nusername: mlflow\npassword: s3cr3t"]
        V2["secret/mlops/minio\naccess-key: ...\nsecret-key: ..."]
    end

    subgraph K8S["☸️ Kubernetes Cluster"]
        ESO["External Secrets\nOperator Pod"]
        SEC1["K8s Secret\nmlflow-db-credentials\n(created by ESO)"]
        SEC2["K8s Secret\nminio-credentials\n(created by ESO)"]
        MLFLOW_POD["MLflow Pod\nenv: DB_PASSWORD\nfrom secretKeyRef"]
        MINIO_POD["MinIO Pod\nenv: MINIO_ACCESS_KEY\nfrom secretKeyRef"]
    end

    CSS -->|ESO reads backend config| ESO
    ES1 -->|ESO reads what to fetch| ESO
    ES2 -->|ESO reads what to fetch| ESO

    ESO -->|authenticate via\nK8s ServiceAccount| VAULT
    VAULT --> V1 & V2
    V1 -->|ESO writes| SEC1
    V2 -->|ESO writes| SEC2
    SEC1 -->|mounted as env var| MLFLOW_POD
    SEC2 -->|mounted as env var| MINIO_POD
```

**What lives where:**

| Location | Contains | Secret values? |
|---|---|---|
| Git | `ClusterSecretStore`, `ExternalSecret` CRDs | ❌ Never |
| Vault | Actual passwords, keys, tokens | ✅ Yes — encrypted |
| K8s Secrets | Copy of values, synced by ESO | ✅ Yes — in cluster only |
| Pod env vars | Values injected at runtime | ✅ Yes — in memory only |

---

## Diagram 3: 4-Layer GitOps — Who Owns What

```mermaid
flowchart TD
    subgraph BOOTSTRAP["Layer 0 — clusters/\nOwner: Platform/SRE\nChanges: only when adding a new cluster"]
        B_S[clusters/staging/\ninfra + platform + apps pipecd configs]
        B_P[clusters/production/\ninfra + platform + apps pipecd configs]
    end

    subgraph INFRA["Layer 1 — infrastructure/\nOwner: Platform/SRE\nChanges: rarely — tool upgrades only"]
        I1[namespaces/ — all K8s namespaces]
        I2[cert-manager/ — TLS certificates]
        I3[ingress-nginx/ — HTTP routing]
        I4[external-secrets/ — Vault bridge]
    end

    subgraph PLATFORM["Layer 2 — platform/\nOwner: Platform/MLOps team\nChanges: tool version upgrades"]
        P1[vault/ — secret store]
        P2[mlflow/ — experiment tracking + registry]
        P3[minio/ — artifact + data storage]
        P4[monitoring/ — Prometheus + Grafana]
    end

    subgraph APPS["Layer 3 — apps/\nOwner: ML Engineering teams\nChanges: every model PR"]
        A0[_chart/ml-model/ — shared Helm chart]
        A1[house-price-predictor/\nvalues × 3 + pipecd × 2]
        A2[churn-predictor/\nvalues × 3 + pipecd × 2]
        AN[new-model/\nCopy _template. Fill 4 fields. Push.]
    end

    BOOTSTRAP -->|tells PipeCD what to manage| INFRA
    INFRA     -->|namespaces ready| PLATFORM
    PLATFORM  -->|Vault running, MLflow running| APPS
    A0        -->|shared chart used by all| A1 & A2 & AN
```

---

## Diagram 4: PipeCD Deploy Pipeline — Staging vs Production

```mermaid
flowchart TD
    subgraph STAGING["Staging Pipeline (K8S_SYNC)"]
        S1[PipeCD detects\nnew image tag in Git]
        S2[helm template\napps/_chart/ml-model\n-f values.yaml\n-f values-staging.yaml]
        S3[kubectl apply\nto mlops-staging namespace]
        S4[Wait for pods Ready]
        S5[✅ Staging live\nhttp://staging.model.domain.com]
        S1-->S2-->S3-->S4-->S5
    end

    subgraph PRODUCTION["Production Pipeline (Canary)"]
        P1[PipeCD detects\nnew image tag in Git]
        P2[K8S_CANARY_ROLLOUT\n20% of pods = new version\n80% of pods = old version]
        P3[Real traffic split\n20% → new model\n80% → old model]
        P4[WAIT_APPROVAL\nML team reviews metrics\nin PipeCD UI]
        P5{Approved?}
        P6[K8S_PRIMARY_ROLLOUT\n100% pods = new version]
        P7[K8S_CANARY_CLEAN\nremove canary pods]
        P8[✅ Production updated]
        P9[❌ ROLLBACK\nrestore old version\nauto-triggered]
        P1-->P2-->P3-->P4-->P5
        P5-->|Yes|P6-->P7-->P8
        P5-->|No / Timeout|P9
    end
```

---

## Diagram 5: Bootstrap — Destroy and Recreate Any Environment

```mermaid
flowchart LR
    subgraph DESTROY["💥 Disaster Scenario"]
        D[Staging cluster crashed\nor corrupted]
    end

    subgraph REBUILD["🔧 Rebuild (from Git only)"]
        R1["./scripts/bootstrap-cluster.sh staging"]
        R2[Step 1\nkubectl apply namespaces]
        R3[Step 2\nhelm install cert-manager]
        R4[Step 3\nhelm install ingress-nginx]
        R5[Step 4\nhelm install external-secrets]
        R6[Step 5\nhelm install vault\nvault-init.sh]
        R7[Step 6\nhelm install mlflow + minio]
        R8[Step 7\nhelm install monitoring]
        R9[Step 8\nhelm install piped]
        R10[PipeCD deploys all apps\nfrom Git]
        R1-->R2-->R3-->R4-->R5-->R6-->R7-->R8-->R9-->R10
    end

    subgraph RESULT["✅ Result"]
        RES[Identical staging environment\nin ~15 minutes\nZERO manual kubectl commands]
    end

    D --> REBUILD --> RESULT
```

---

## Multi-Cloud Portability — Switch with One File Change

```mermaid
flowchart TD
    subgraph APPS["Apps (never change)"]
        ES[ExternalSecret CRDs\nreference: vault-backend]
    end

    subgraph STORE["ClusterSecretStore\n(change ONLY this file)"]
        CSS{Which backend?}
    end

    subgraph BACKENDS["Secret Backends"]
        VAULT[HashiCorp Vault\non-premise / any cloud]
        AWS[AWS Secrets Manager\nonly on AWS]
        GCP[GCP Secret Manager\nonly on GCP]
        AZ[Azure Key Vault\nonly on Azure]
    end

    ES --> CSS
    CSS -->|on-premise or any cloud| VAULT
    CSS -->|AWS only| AWS
    CSS -->|GCP only| GCP
    CSS -->|Azure only| AZ
```

**Switching clouds = change 1 file (`cluster-secret-store.yaml`) + push to Git.**
All `ExternalSecret` CRDs, all app configs → zero changes needed.
