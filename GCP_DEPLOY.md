# GCP Deployment Guide — Mealie

Deploys Mealie to `mealie.barretta.dev` on GCP project `default-197520` using OpenTofu.

**Architecture:** Cloud Run → Cloud SQL (PostgreSQL 15) + GCS bucket (`/app/data/`) + Cloud DNS  
**Auth:** Google OIDC (sign in with Google) + local password fallback  
**Cost:** ~$9–10/month

---

## Prerequisites

Install the following tools before starting:

- [gcloud CLI](https://cloud.google.com/sdk/docs/install)
- [OpenTofu](https://opentofu.org/docs/intro/install/) (`tofu`)
- [Docker](https://docs.docker.com/get-docker/) (with the daemon running)

Authenticate with GCP:

```bash
gcloud auth login
gcloud auth application-default login
```

---

## First-Time Deployment

### 1. Create a Google OAuth2 credential

This enables Google sign-in in Mealie.

1. Go to [GCP Console → APIs & Services → Credentials](https://console.cloud.google.com/apis/credentials?project=default-197520)
2. Click **Create Credentials → OAuth 2.0 Client ID**
3. Application type: **Web application**
4. Add authorized redirect URI: `https://mealie.barretta.dev/login`
5. Save the **Client ID** and **Client Secret** — you'll need them in the next step

### 2. Configure terraform.tfvars

```bash
cp deploy/terraform/terraform.tfvars.example deploy/terraform/terraform.tfvars
```

Edit `deploy/terraform/terraform.tfvars` and set your `oidc_client_id`:

```hcl
oidc_client_id = "YOUR_CLIENT_ID.apps.googleusercontent.com"
```

Leave `image_uri` at the default for now — you'll update it after the image is built.

### 3. Run the deploy script

From the repo root:

```bash
./deploy/scripts/deploy.sh v3.15.1
```

The script will walk through these steps automatically, pausing where manual input is needed:

| Step | What happens |
|------|-------------|
| 0 | Checks prerequisites and GCP credentials |
| 1 | Creates the OpenTofu state bucket in GCS (one-time) |
| 2 | Enables GCP APIs, creates Artifact Registry and Secret Manager containers, then **prompts you for the Postgres password and OIDC client secret** |
| 3 | Builds the Docker image and pushes it to Artifact Registry, then **pauses so you can update `image_uri` in `terraform.tfvars`** |
| 4 | Runs `tofu apply` to provision all remaining infrastructure |
| 5 | Prints Cloud DNS nameservers for the GoDaddy migration |
| 6 | Creates the Cloud Run custom domain mapping (issues a CNAME to `ghs.googlehosted.com.`) |
| 7 | Prints a summary with the Cloud Run URL and next steps |

### 4. Verify domain ownership with Google

Before Cloud Run will accept the domain mapping, you must verify ownership of `barretta.dev`:

1. Go to [Google Search Console](https://search.google.com/search-console) → **Add property** → **Domain** → enter `barretta.dev`
2. Complete verification (Google will confirm once it can resolve your domain)

This only needs to be done once.

### 5. Migrate DNS from GoDaddy to Cloud DNS

Before switching nameservers, check GoDaddy for any existing records (MX, TXT, etc.) that must be preserved. Add them to `deploy/terraform/dns.tf` using the commented templates already in that file, then run `tofu apply`.

The CNAME record for `mealie.barretta.dev → ghs.googlehosted.com.` is already in `dns.tf` and will be created automatically by `tofu apply`.

Switch nameservers in GoDaddy to the 4 values printed in step 5 of the deploy script:

```
ns-cloud-d1.googledomains.com
ns-cloud-d2.googledomains.com
ns-cloud-d3.googledomains.com
ns-cloud-d4.googledomains.com
```

Then wait 24–48 hours for DNS propagation.

### 6. SSL certificate

Google automatically provisions an SSL certificate for `mealie.barretta.dev` once the CNAME resolves correctly. This takes ~15–30 minutes after DNS propagates.

Check status:
```bash
gcloud beta run domain-mappings describe \
  --domain=mealie.barretta.dev \
  --region=us-east1
```

### 7. First login

1. Visit the Cloud Run URL printed in step 7 of the deploy script (works before DNS is live)
2. Log in with the default admin credentials:
   - **Email:** `changeme@example.com`
   - **Password:** `MyPassword`
3. **Immediately** go to **Settings → Profile** and change the email and password
4. To add yourself as a Google sign-in user: **Admin → Users → Invite Link**, open the link, sign in with Google

---

## Redeployment

### Deploy a new Mealie version

```bash
# Build and push the new image
./deploy/scripts/build-push.sh v3.16.0

# Update image_uri in terraform.tfvars to the new tag, then apply
cd deploy/terraform
tofu apply
```

Cloud Run performs a zero-downtime rolling deploy — the new revision receives traffic only after its startup probe passes.

### Change configuration (env vars, secrets, etc.)

Edit the relevant `.tf` file in `deploy/terraform/`, then:

```bash
cd deploy/terraform && tofu apply
```

### Rotate the Postgres password

```bash
# Add a new secret version
echo -n "NewPassword" | gcloud secrets versions add mealie-postgres-password --data-file=-

# Update the Cloud SQL user to match
gcloud sql users set-password mealie \
  --instance=$(cd deploy/terraform && tofu output -raw cloud_sql_connection_name | cut -d: -f3) \
  --password="NewPassword" \
  --project=default-197520

# Regenerate the postgres-url secret and redeploy
cd deploy/terraform && tofu apply
```

### Rotate the Gmail App Password

```bash
echo -n "new-app-password" | gcloud secrets versions add mealie-smtp-password --data-file=-
cd deploy/terraform && tofu apply
```

### Rotate the OIDC client secret

```bash
echo -n "NewOIDCSecret" | gcloud secrets versions add mealie-oidc-client-secret --data-file=-
cd deploy/terraform && tofu apply
```

---

## Useful Commands

```bash
# View live Cloud Run logs
gcloud logging read \
  'resource.type="cloud_run_revision" AND resource.labels.service_name="mealie"' \
  --project=default-197520 --limit=50 --format="value(timestamp,textPayload)"

# Check Cloud Run service status
gcloud run services describe mealie --region=us-east1 --project=default-197520

# List deployed revisions
gcloud run revisions list --service=mealie --region=us-east1 --project=default-197520

# Check domain mapping / SSL status
gcloud beta run domain-mappings describe \
  --domain=mealie.barretta.dev --region=us-east1

# View current Cloud DNS nameservers
cd deploy/terraform && tofu output cloud_dns_nameservers

# Open Mealie directly (bypasses custom domain)
cd deploy/terraform && open $(tofu output -raw cloud_run_url)
```

---

## File Reference

```
deploy/
├── terraform/
│   ├── main.tf           # Provider, API enablement, Artifact Registry
│   ├── variables.tf      # All input variables
│   ├── outputs.tf        # Cloud Run URL, DNS nameservers, etc.
│   ├── database.tf       # Cloud SQL PostgreSQL 15 (db-f1-micro)
│   ├── storage.tf        # GCS bucket mounted at /app/data/
│   ├── secrets.tf        # Secret Manager (postgres password, OIDC secret, postgres URL)
│   ├── iam.tf            # Service account and IAM bindings
│   ├── cloudrun.tf       # Cloud Run service definition
│   ├── dns.tf            # Cloud DNS zone + mealie.barretta.dev CNAME record
│   └── terraform.tfvars.example
└── scripts/
    ├── deploy.sh         # Full first-time deployment orchestration
    └── build-push.sh     # Build image and push to Artifact Registry
```
