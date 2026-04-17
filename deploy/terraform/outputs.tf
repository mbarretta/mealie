output "cloud_run_url" {
  value       = google_cloud_run_v2_service.mealie.uri
  description = "Direct Cloud Run URL (use for testing before custom domain is live)"
}

output "artifact_registry_repo" {
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/mealie"
  description = "Artifact Registry repo URL — images pushed here as mealie:TAG"
}

output "cloud_sql_connection_name" {
  value       = google_sql_database_instance.mealie.connection_name
  description = "Cloud SQL instance connection name"
}

output "cloud_sql_public_ip" {
  value       = google_sql_database_instance.mealie.public_ip_address
  description = "Cloud SQL public IP (used by Auth Proxy — not for direct connections)"
}

output "data_bucket_name" {
  value       = google_storage_bucket.mealie_data.name
  description = "GCS bucket mounted at /app/data/ inside the container"
}

output "cloud_dns_nameservers" {
  value       = google_dns_managed_zone.barretta_dev.name_servers
  description = "Update GoDaddy nameservers to these values to complete DNS migration"
}

output "mealie_service_account" {
  value       = google_service_account.mealie_runner.email
  description = "Cloud Run service account email"
}
