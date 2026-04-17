# Dedicated service account for the Cloud Run service
resource "google_service_account" "mealie_runner" {
  account_id   = "mealie-runner"
  display_name = "Mealie Cloud Run Service Account"
}

# Read secrets from Secret Manager
resource "google_secret_manager_secret_iam_member" "runner_postgres_password" {
  secret_id = google_secret_manager_secret.postgres_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.mealie_runner.email}"
}

resource "google_secret_manager_secret_iam_member" "runner_smtp_password" {
  secret_id = google_secret_manager_secret.smtp_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.mealie_runner.email}"
}

resource "google_secret_manager_secret_iam_member" "runner_postgres_url" {
  secret_id = google_secret_manager_secret.postgres_url.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.mealie_runner.email}"
}

resource "google_secret_manager_secret_iam_member" "runner_oidc_client_secret" {
  secret_id = google_secret_manager_secret.oidc_client_secret.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.mealie_runner.email}"
}

# Read/write GCS bucket mounted at /app/data/
resource "google_storage_bucket_iam_member" "runner_gcs_data" {
  bucket = google_storage_bucket.mealie_data.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.mealie_runner.email}"
}

# Connect to Cloud SQL via the Auth Proxy sidecar
resource "google_project_iam_member" "runner_sql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.mealie_runner.email}"
}

# Pull images from Artifact Registry
resource "google_artifact_registry_repository_iam_member" "runner_ar_reader" {
  repository = google_artifact_registry_repository.mealie.name
  location   = var.region
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${google_service_account.mealie_runner.email}"
}

# Allow unauthenticated HTTP requests (Cloud Run handles public access;
# the app itself enforces authentication via OIDC/password login)
resource "google_cloud_run_v2_service_iam_member" "public_invoker" {
  name     = google_cloud_run_v2_service.mealie.name
  location = var.region
  role     = "roles/run.invoker"
  member   = "allUsers"
}
