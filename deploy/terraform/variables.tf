variable "project_id" {
  type        = string
  description = "GCP project ID"
  default     = "default-197520"
}

variable "region" {
  type        = string
  description = "GCP region"
  default     = "us-east1"
}

variable "domain" {
  type        = string
  description = "Custom domain for Mealie"
  default     = "mealie.barretta.dev"
}

variable "dns_zone_domain" {
  type        = string
  description = "Root domain for Cloud DNS managed zone"
  default     = "barretta.dev"
}

variable "image_uri" {
  type        = string
  description = "Full Artifact Registry image URI (set after running build-push.sh)"
  default     = "us-east1-docker.pkg.dev/default-197520/docker/mealie:latest"
}

variable "oidc_client_id" {
  type        = string
  description = "Google OAuth2 client ID for OIDC authentication"
  # Set in terraform.tfvars (not committed)
}

variable "db_tier" {
  type        = string
  description = "Cloud SQL instance tier"
  default     = "db-f1-micro"
}

variable "cloud_run_min_instances" {
  type        = number
  description = "Minimum Cloud Run instances (1 keeps APScheduler alive, avoids cold starts)"
  default     = 1
}

variable "cloud_run_max_instances" {
  type        = number
  description = "Maximum Cloud Run instances (1 prevents GCS FUSE concurrent write issues)"
  default     = 1
}

variable "timezone" {
  type        = string
  description = "Timezone for Mealie scheduled tasks"
  default     = "America/New_York"
}
