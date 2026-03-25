# Secret Backend Migration Guide
## How to Switch Clouds Without Changing Any App Config

The entire secret abstraction works like this:

```
ExternalSecret (in app)          never changes — same on all clouds
        ↓  references
ClusterSecretStore               change ONLY THIS FILE when switching backends
        ↓  connects to
Secret Backend                   Vault / AWS SM / GCP SM / Azure KV
```

---

## Current: HashiCorp Vault (default — works everywhere)

```yaml
# cluster-secret-store.yaml
spec:
  provider:
    vault:
      server: "http://vault.infra-system.svc.cluster.local:8200"
      auth:
        kubernetes:
          role: "external-secrets"
```

**Use when:** On-premise, any cloud, mixed environments, maximum portability.

---

## Switch to: AWS Secrets Manager

```yaml
spec:
  provider:
    aws:
      service: SecretsManager
      region: ap-south-1
      auth:
        jwt:
          serviceAccountRef:
            name: external-secrets-sa
            namespace: infra-system
```

**Use when:** Running fully on AWS EKS and want managed service.

---

## Switch to: GCP Secret Manager

```yaml
spec:
  provider:
    gcpsm:
      projectID: "your-gcp-project-id"
      auth:
        workloadIdentity:
          clusterLocation: asia-south1
          clusterName: your-cluster
          serviceAccountRef:
            name: external-secrets-sa
            namespace: infra-system
```

**Use when:** Running on GKE.

---

## Switch to: Azure Key Vault

```yaml
spec:
  provider:
    azurekv:
      tenantId: "your-tenant-id"
      vaultUrl: "https://your-vault.vault.azure.net"
      authType: WorkloadIdentity
      serviceAccountRef:
        name: external-secrets-sa
        namespace: infra-system
```

**Use when:** Running on AKS.

---

## The Key Point

When you switch backends, you change **ONE file**: `cluster-secret-store.yaml`

All `ExternalSecret` CRDs in `infrastructure/external-secrets/examples/`
and in every app stay **completely unchanged**.

This is why ESO + Vault is the right abstraction — the apps are fully
decoupled from where the secrets are actually stored.
