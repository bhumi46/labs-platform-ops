#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────────────
# bootstrap-cluster.sh
#
# Recreates a FULL environment from scratch using only this Git repo.
# This is the GitOps superpower: destroy → rebuild = identical environment.
#
# Usage:
#   ./scripts/bootstrap-cluster.sh staging
#   ./scripts/bootstrap-cluster.sh production
#
# Prerequisites:
#   - kubectl configured and pointing to the target cluster
#   - helm installed
#   - PipeCD control plane already running
# ──────────────────────────────────────────────────────────────────────────────
set -euo pipefail

ENV="${1:-staging}"

echo "══════════════════════════════════════════════════════"
echo "  Bootstrapping ${ENV} cluster from Git"
echo "══════════════════════════════════════════════════════"

# ── Step 1: Namespaces ────────────────────────────────────────────────────────
echo ""
echo "Step 1/6: Creating namespaces..."
kubectl apply -f infrastructure/namespaces/namespaces.yaml

# ── Step 2: cert-manager ─────────────────────────────────────────────────────
echo ""
echo "Step 2/6: Installing cert-manager (TLS)..."
helm repo add jetstack https://charts.jetstack.io --force-update
helm upgrade --install cert-manager jetstack/cert-manager \
  --namespace infra-system \
  --set installCRDs=true \
  --wait

# ── Step 3: ingress-nginx ─────────────────────────────────────────────────────
echo ""
echo "Step 3/6: Installing ingress-nginx..."
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx --force-update
helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
  --namespace infra-system \
  --wait

# ── Step 4: External Secrets Operator ────────────────────────────────────────
echo ""
echo "Step 4/6: Installing External Secrets Operator..."
helm repo add external-secrets https://charts.external-secrets.io --force-update
helm upgrade --install external-secrets external-secrets/external-secrets \
  --namespace infra-system \
  -f infrastructure/external-secrets/values.yaml \
  --wait

kubectl apply -f infrastructure/external-secrets/cluster-secret-store.yaml

# ── Step 5: Platform services (MLflow, MinIO, Monitoring) ────────────────────
echo ""
echo "Step 5/6: Installing platform services..."

# MinIO (object storage — must come before MLflow)
helm repo add minio https://charts.min.io --force-update
helm upgrade --install minio minio/minio \
  --namespace mlops-platform \
  -f platform/minio/values.yaml \
  --wait

# MLflow (experiment tracking — depends on MinIO)
helm repo add community-charts https://community-charts.github.io/helm-charts --force-update
helm upgrade --install mlflow community-charts/mlflow \
  --namespace mlops-platform \
  -f platform/mlflow/values.yaml \
  -f platform/mlflow/values-${ENV}.yaml \
  --wait

# Monitoring (Prometheus + Grafana)
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --namespace mlops-platform \
  -f platform/monitoring/values.yaml \
  --wait

# ── Step 6: Install PipeCD Piped agent ───────────────────────────────────────
echo ""
echo "Step 6/6: Installing PipeCD Piped agent..."
helm repo add pipecd https://charts.pipecd.dev --force-update
helm upgrade --install piped pipecd/piped \
  --namespace pipecd-system \
  -f platform/piped/${ENV}-piped-values.yaml \
  --wait

# ── Done ──────────────────────────────────────────────────────────────────────
echo ""
echo "══════════════════════════════════════════════════════"
echo "✅  ${ENV} cluster bootstrapped successfully!"
echo ""
echo "  MLflow:    https://mlflow.${ENV}.yourdomain.com"
echo "  Grafana:   https://grafana.${ENV}.yourdomain.com"
echo "  PipeCD:    Register apps in PipeCD UI then apps will auto-deploy"
echo "══════════════════════════════════════════════════════"
