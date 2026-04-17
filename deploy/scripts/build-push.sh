#!/usr/bin/env bash
# Build the Mealie Docker image and push it to Artifact Registry.
# Usage: ./scripts/build-push.sh [TAG]
# Example: ./scripts/build-push.sh v3.15.1
set -euo pipefail

PROJECT_ID="default-197520"
REGION="us-east1"
TAG="${1:-latest}"
REPO="${REGION}-docker.pkg.dev/${PROJECT_ID}/docker"
IMAGE="${REPO}/mealie:${TAG}"

# Resolve repo root (script lives at deploy/scripts/)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

echo "==> Configuring Docker auth for Artifact Registry"
gcloud auth configure-docker "${REGION}-docker.pkg.dev" --quiet

echo "==> Building Mealie image (linux/amd64) — tag: ${TAG}"
docker build \
  --file "${REPO_ROOT}/docker/Dockerfile" \
  --platform linux/amd64 \
  --tag "${IMAGE}" \
  "${REPO_ROOT}"

echo "==> Pushing ${IMAGE}"
docker push "${IMAGE}"

echo ""
echo "Done. Image: ${IMAGE}"
echo ""
echo "Update deploy/terraform/terraform.tfvars:"
echo "  image_uri = \"${IMAGE}\""
