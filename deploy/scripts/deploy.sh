#!/usr/bin/env bash
# Full deployment orchestration for Mealie on GCP.
# Run each step in order — see comments for what requires manual action.
set -euo pipefail

PROJECT_ID="default-197520"
REGION="us-east1"
DOMAIN="mealie.barretta.dev"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_DIR="${SCRIPT_DIR}/../terraform"

# ─────────────────────────────────────────────────────────────────────────────
step() { echo ""; echo "══════════════════════════════════════════"; echo "  $*"; echo "══════════════════════════════════════════"; }
# ─────────────────────────────────────────────────────────────────────────────

# ── STEP 0: Prerequisites check ───────────────────────────────────────────────
step "0. Checking prerequisites"
command -v gcloud   >/dev/null || { echo "ERROR: gcloud not found"; exit 1; }
command -v docker   >/dev/null || { echo "ERROR: docker not found"; exit 1; }
command -v tofu >/dev/null || { echo "ERROR: opentofu not found (install from https://opentofu.org)"; exit 1; }

# Verify Application Default Credentials are configured (required by OpenTofu)
gcloud auth application-default print-access-token &>/dev/null \
  || { echo "ERROR: GCP Application Default Credentials not set up."; echo "Run: gcloud auth application-default login"; exit 1; }

gcloud config set project "${PROJECT_ID}" --quiet
echo "Project: ${PROJECT_ID}"
echo "Region:  ${REGION}"

# ── STEP 1: Create Terraform state bucket (one-time) ─────────────────────────
step "1. Creating Terraform state bucket (safe to re-run)"
STATE_BUCKET="mealie-tfstate-${PROJECT_ID}"
if ! gsutil ls "gs://${STATE_BUCKET}" &>/dev/null; then
  gsutil mb -l "${REGION}" "gs://${STATE_BUCKET}"
  gsutil versioning set on "gs://${STATE_BUCKET}"
  echo "Created: gs://${STATE_BUCKET}"
else
  echo "Already exists: gs://${STATE_BUCKET}"
fi

# ── STEP 2: Bootstrap secret containers ───────────────────────────────────────
step "2. Bootstrapping Secret Manager containers"
cd "${TF_DIR}"
tofu init -reconfigure

tofu apply \
  -target=google_project_service.apis \
  -target=google_artifact_registry_repository.mealie \
  -target=google_secret_manager_secret.postgres_password \
  -target=google_secret_manager_secret.oidc_client_secret \
  -auto-approve

echo ""
echo "Now seed the secret values (you will be prompted):"
echo ""
read -rsp "  Enter Postgres password: " PG_PASS; echo
echo -n "${PG_PASS}" | gcloud secrets versions add mealie-postgres-password --data-file=-
unset PG_PASS

read -rsp "  Enter OIDC client secret: " OIDC_SECRET; echo
echo -n "${OIDC_SECRET}" | gcloud secrets versions add mealie-oidc-client-secret --data-file=-
unset OIDC_SECRET

echo "Secrets seeded."

# ── STEP 3: Build and push image ──────────────────────────────────────────────
step "3. Building and pushing Mealie image"
TAG="${1:-v3.15.1}"
"${SCRIPT_DIR}/build-push.sh" "${TAG}"

IMAGE="us-east1-docker.pkg.dev/${PROJECT_ID}/docker/mealie:${TAG}"
echo ""
echo "Set image_uri in terraform.tfvars to:"
echo "  image_uri = \"${IMAGE}\""
echo ""
read -rp "Press Enter once you've updated terraform.tfvars with the image URI and oidc_client_id..."

# ── STEP 4: Full Terraform apply ───────────────────────────────────────────────
step "4. Applying full Terraform configuration"
tofu apply

# ── STEP 5: DNS migration instructions ────────────────────────────────────────
step "5. DNS migration (manual)"
echo ""
echo "Cloud DNS nameservers for barretta.dev:"
tofu output cloud_dns_nameservers
echo ""
echo "ACTION REQUIRED:"
echo "  1. Add any existing GoDaddy DNS records (MX, TXT, etc.) to dns.tf first"
echo "  2. Run 'tofu apply' again to create those records in Cloud DNS"
echo "  3. Log into GoDaddy → DNS Settings → change nameservers to the 4 values above"
echo "  4. Wait 24-48 hours for DNS propagation"

# ── STEP 6: Cloud Run custom domain mapping ────────────────────────────────────
step "6. Creating Cloud Run custom domain mapping"
echo ""
echo "First, verify domain ownership in GCP Console if prompted:"
echo "  https://console.cloud.google.com/run/domains"
echo ""
gcloud beta run domain-mappings create \
  --service=mealie \
  --domain="${DOMAIN}" \
  --region="${REGION}" || true

echo ""
echo "DNS record for the domain mapping:"
gcloud beta run domain-mappings describe \
  --domain="${DOMAIN}" \
  --region="${REGION}" \
  --format="table(status.resourceRecords[].name, status.resourceRecords[].rrdata, status.resourceRecords[].type)" \
  2>/dev/null || echo "(domain mapping may still be provisioning — run describe again in a minute)"

echo ""
echo "The CNAME record (ghs.googlehosted.com.) is already in dns.tf."
echo "Run 'tofu apply' if you haven't already, then update GoDaddy nameservers."

# ── STEP 7: Final status ───────────────────────────────────────────────────────
step "7. Deployment summary"
echo ""
echo "Cloud Run URL (for testing before DNS): $(tofu output -raw cloud_run_url)"
echo "Target domain: https://${DOMAIN}"
echo ""
echo "NEXT STEPS:"
echo "  1. Update mealie_a record in dns.tf with the IP from step 6"
echo "  2. tofu apply  (to update DNS record)"
echo "  3. Wait for DNS propagation + SSL cert provisioning (~15-30 min after DNS)"
echo "  4. Visit https://${DOMAIN}"
echo "  5. Log in with: changeme@example.com / MyPassword"
echo "  6. IMMEDIATELY change the admin email and password in Settings"
echo "  7. Invite yourself: Admin → Users → Invite Link (sign in with Google)"
