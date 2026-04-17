resource "random_id" "db_suffix" {
  byte_length = 4
}

resource "google_sql_database_instance" "mealie" {
  name             = "mealie-postgres-${random_id.db_suffix.hex}"
  database_version = "POSTGRES_15"
  region           = var.region

  # Prevent accidental deletion of the database
  deletion_protection = true

  settings {
    tier              = var.db_tier
    availability_type = "ZONAL"
    disk_size         = 10
    disk_autoresize   = true

    ip_configuration {
      # Public IP is required for Cloud SQL Auth Proxy without a VPC connector.
      # Access is locked down by IAM + SSL — no authorized networks are added.
      ipv4_enabled = true
    }

    backup_configuration {
      enabled    = true
      start_time = "04:00"

      backup_retention_settings {
        retained_backups = 7
        retention_unit   = "COUNT"
      }
    }

    database_flags {
      name  = "max_connections"
      value = "25"
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_sql_database" "mealie" {
  name     = "mealie"
  instance = google_sql_database_instance.mealie.name
}

resource "google_sql_user" "mealie" {
  name     = "mealie"
  instance = google_sql_database_instance.mealie.name
  # Password is managed via Secret Manager and injected at runtime.
  # This resource creates the user; the actual password must match the
  # value stored in the mealie-postgres-password secret.
  password = data.google_secret_manager_secret_version.postgres_password.secret_data
}
