# Secret Manager resources for sensitive configuration values.
# Terraform creates the secret containers here; the actual secret values
# must be seeded manually (see deploy/scripts/deploy.sh bootstrap step).
# This avoids storing plaintext secrets in Terraform state.

resource "google_secret_manager_secret" "postgres_password" {
  secret_id = "mealie-postgres-password"

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret" "oidc_client_secret" {
  secret_id = "mealie-oidc-client-secret"

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

# Data sources to read the current secret versions at apply time.
# These are used to set the Cloud SQL user password and to verify
# secrets exist before creating the Cloud Run service.
data "google_secret_manager_secret_version" "postgres_password" {
  secret  = google_secret_manager_secret.postgres_password.secret_id
  version = "latest"
}

data "google_secret_manager_secret_version" "oidc_client_secret" {
  secret  = google_secret_manager_secret.oidc_client_secret.secret_id
  version = "latest"
}

# Full PostgreSQL connection URL using the Cloud SQL Unix socket path.
# Terraform constructs this at apply time from the password + instance connection name.
# The Cloud Run container reads it via POSTGRES_URL_OVERRIDE_FILE.
# Format: postgresql://user:pass@/dbname?host=/cloudsql/PROJECT:REGION:INSTANCE
resource "google_secret_manager_secret" "smtp_password" {
  secret_id = "mealie-smtp-password"

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret" "postgres_url" {
  secret_id = "mealie-postgres-url"

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_version" "postgres_url" {
  secret = google_secret_manager_secret.postgres_url.id
  secret_data = "postgresql://mealie:${data.google_secret_manager_secret_version.postgres_password.secret_data}@/mealie?host=/cloudsql/${google_sql_database_instance.mealie.connection_name}"

  depends_on = [google_sql_database_instance.mealie]
}
