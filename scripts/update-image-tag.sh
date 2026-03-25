#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────────────
# update-image-tag.sh
#
# Called by GitHub Actions CI (in the MODEL repo) to update the image tag
# in THIS GitOps repo. This is the bridge between CI and CD.
#
# Usage:
#   ./scripts/update-image-tag.sh \
#     --app house-price-predictor \
#     --env staging \
#     --tag sha-abc1234567890 \
#     --commit-sha abc1234567890 \
#     --pr-number 42
#
# Prerequisites (set as CI environment variables / secrets):
#   GITHUB_TOKEN — token with write access to this GitOps repo
#   GITOPS_REPO  — e.g., "YOUR_ORG/mlops-gitops"
# ──────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# ── Parse arguments ───────────────────────────────────────────────────────────
APP=""
ENV=""
TAG=""
COMMIT_SHA=""
PR_NUMBER=""

while [[ $# -gt 0 ]]; do
  case $1 in
    --app)       APP="$2";        shift 2 ;;
    --env)       ENV="$2";        shift 2 ;;
    --tag)       TAG="$2";        shift 2 ;;
    --commit-sha) COMMIT_SHA="$2"; shift 2 ;;
    --pr-number)  PR_NUMBER="$2";  shift 2 ;;
    *) echo "Unknown arg: $1"; exit 1 ;;
  esac
done

[[ -z "$APP" || -z "$ENV" || -z "$TAG" ]] && {
  echo "Error: --app, --env, and --tag are required"
  exit 1
}

# ── Resolve the correct values file to update ────────────────────────────────
# Helm values file:    apps/<app>/helm/values-<env>.yaml   (primary)
# Kustomize fallback:  apps/<app>/overlays/<env>/kustomization.yaml
HELM_VALUES="apps/${APP}/helm/values-${ENV}.yaml"
KUST_PATH="apps/${APP}/overlays/${ENV}/kustomization.yaml"

echo "──────────────────────────────────────────────"
echo "Updating GitOps repo"
echo "  App:  ${APP}"
echo "  Env:  ${ENV}"
echo "  Tag:  ${TAG}"
echo "──────────────────────────────────────────────"

# ── Update image tag ──────────────────────────────────────────────────────────
if [[ -f "${HELM_VALUES}" ]]; then
  # Helm path: update `tag:` field in values-<env>.yaml
  TARGET_FILE="${HELM_VALUES}"
  sed -i "s|  tag: .*|  tag: ${TAG}    # AUTO-UPDATED: ${COMMIT_SHA}|g" "${TARGET_FILE}"
  echo "Updated (Helm) ${TARGET_FILE}:"
  grep "tag:" "${TARGET_FILE}"
elif [[ -f "${KUST_PATH}" ]]; then
  # Kustomize fallback: update `newTag:` in kustomization.yaml
  TARGET_FILE="${KUST_PATH}"
  sed -i "s|newTag: .*|newTag: ${TAG}  # AUTO-UPDATED: ${COMMIT_SHA}|g" "${TARGET_FILE}"
  echo "Updated (Kustomize) ${TARGET_FILE}:"
  grep "newTag" "${TARGET_FILE}"
else
  echo "Error: No values file found at ${HELM_VALUES} or ${KUST_PATH}"
  exit 1
fi

# ── Commit the change ─────────────────────────────────────────────────────────
git config user.email "ci-bot@github.com"
git config user.name "CI Bot"
git add "${TARGET_FILE}"

COMMIT_MSG="chore(${ENV}): update ${APP} to ${TAG}"
if [[ -n "$PR_NUMBER" ]]; then
  COMMIT_MSG="${COMMIT_MSG} (PR #${PR_NUMBER})"
fi

git commit -m "${COMMIT_MSG}"
git push

echo "✅ GitOps repo updated. PipeCD will deploy in ~1 minute."
