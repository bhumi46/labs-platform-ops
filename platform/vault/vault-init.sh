#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────────────
# vault-init.sh — Run ONCE after Vault is installed
#
# What this does:
#   1. Initializes Vault (generates unseal keys + root token)
#   2. Unseals Vault
#   3. Enables Kubernetes auth (so pods can authenticate using their ServiceAccount)
#   4. Creates a policy for External Secrets Operator
#   5. Creates a role binding ESO's ServiceAccount to the policy
#   6. Stores the MLOps platform secrets
#
# Run: bash platform/vault/vault-init.sh
# ──────────────────────────────────────────────────────────────────────────────
set -euo pipefail

VAULT_ADDR="http://vault.infra-system.svc.cluster.local:8200"
VAULT_NAMESPACE="infra-system"
VAULT_POD=$(kubectl get pod -n $VAULT_NAMESPACE -l app.kubernetes.io/name=vault -o jsonpath='{.items[0].metadata.name}')

echo "Vault pod: $VAULT_POD"

# ── Step 1: Initialize Vault ──────────────────────────────────────────────────
echo "Initializing Vault..."
INIT_OUTPUT=$(kubectl exec -n $VAULT_NAMESPACE $VAULT_POD -- vault operator init -format=json)

UNSEAL_KEY_1=$(echo $INIT_OUTPUT | jq -r '.unseal_keys_b64[0]')
UNSEAL_KEY_2=$(echo $INIT_OUTPUT | jq -r '.unseal_keys_b64[1]')
UNSEAL_KEY_3=$(echo $INIT_OUTPUT | jq -r '.unseal_keys_b64[2]')
ROOT_TOKEN=$(echo $INIT_OUTPUT   | jq -r '.root_token')

echo "⚠️  SAVE THESE KEYS SECURELY (outside of Git):"
echo "Unseal Key 1: $UNSEAL_KEY_1"
echo "Unseal Key 2: $UNSEAL_KEY_2"
echo "Unseal Key 3: $UNSEAL_KEY_3"
echo "Root Token:   $ROOT_TOKEN"

# ── Step 2: Unseal Vault (needs 3 of 5 keys) ─────────────────────────────────
echo "Unsealing Vault..."
kubectl exec -n $VAULT_NAMESPACE $VAULT_POD -- vault operator unseal $UNSEAL_KEY_1
kubectl exec -n $VAULT_NAMESPACE $VAULT_POD -- vault operator unseal $UNSEAL_KEY_2
kubectl exec -n $VAULT_NAMESPACE $VAULT_POD -- vault operator unseal $UNSEAL_KEY_3

# ── Step 3: Login and configure ───────────────────────────────────────────────
kubectl exec -n $VAULT_NAMESPACE $VAULT_POD -- vault login $ROOT_TOKEN

# Enable KV v2 secrets engine at path "secret/"
kubectl exec -n $VAULT_NAMESPACE $VAULT_POD -- vault secrets enable -path=secret kv-v2

# ── Step 4: Enable Kubernetes auth ────────────────────────────────────────────
# This lets pods authenticate using their Kubernetes ServiceAccount token
kubectl exec -n $VAULT_NAMESPACE $VAULT_POD -- vault auth enable kubernetes

kubectl exec -n $VAULT_NAMESPACE $VAULT_POD -- vault write auth/kubernetes/config \
  kubernetes_host="https://kubernetes.default.svc.cluster.local:443"

# ── Step 5: Create policy for External Secrets Operator ───────────────────────
kubectl exec -n $VAULT_NAMESPACE $VAULT_POD -- vault policy write external-secrets - <<EOF
path "secret/data/mlops/*" {
  capabilities = ["read", "list"]
}
EOF

# ── Step 6: Bind ESO ServiceAccount to the policy ─────────────────────────────
kubectl exec -n $VAULT_NAMESPACE $VAULT_POD -- vault write auth/kubernetes/role/external-secrets \
  bound_service_account_names=external-secrets-sa \
  bound_service_account_namespaces=infra-system \
  policies=external-secrets \
  ttl=1h

# ── Step 7: Store MLOps platform secrets ──────────────────────────────────────
echo "Storing secrets in Vault..."

# MLflow database credentials
kubectl exec -n $VAULT_NAMESPACE $VAULT_POD -- vault kv put secret/mlops/mlflow-db \
  username="mlflow" \
  password="$(openssl rand -base64 24)"

# MinIO credentials
kubectl exec -n $VAULT_NAMESPACE $VAULT_POD -- vault kv put secret/mlops/minio \
  access-key="mlops-access" \
  secret-key="$(openssl rand -base64 32)"

echo "✅ Vault initialized and configured."
echo "Next: ESO will now fetch secrets automatically via ExternalSecret CRDs."
