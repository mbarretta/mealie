resource "google_cloud_run_v2_service" "mealie" {
  name     = "mealie"
  location = var.region

  # Allow direct internet access — required for Cloud Run domain mapping (no load balancer).
  # Application-level authentication is handled by Mealie's OIDC/password login.
  ingress = "INGRESS_TRAFFIC_ALL"

  template {
    service_account = google_service_account.mealie_runner.email

    # Gen2 execution environment is required for GCS FUSE volume mounts
    execution_environment = "EXECUTION_ENVIRONMENT_GEN2"

    scaling {
      min_instance_count = var.cloud_run_min_instances
      max_instance_count = var.cloud_run_max_instances
    }

    # Allow up to 5 minutes for recipe scraping and long imports
    timeout = "300s"

    containers {
      name  = "mealie"
      image = var.image_uri

      ports {
        name           = "http1"
        container_port = 9000
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "1Gi"
        }
        # Only bill for CPU when actively handling requests (not while idle)
        cpu_idle = true
        # Boost CPU during startup to reduce cold-start latency
        startup_cpu_boost = true
      }

      # ── Database ──────────────────────────────────────────────────────────
      env {
        name  = "DB_ENGINE"
        value = "postgres"
      }
      # Full connection URL using the Cloud SQL Unix socket path.
      # entry.sh load_secrets() reads POSTGRES_URL_OVERRIDE from this file.
      # URL format: postgresql://user:pass@/dbname?host=/cloudsql/PROJECT:REGION:INSTANCE
      env {
        name  = "POSTGRES_URL_OVERRIDE_FILE"
        value = "/run/secrets/postgres/url"
      }

      # ── Application ───────────────────────────────────────────────────────
      env {
        name  = "BASE_URL"
        value = "https://${var.domain}"
      }
      env {
        name  = "API_PORT"
        value = "9000"
      }
      env {
        name  = "TZ"
        value = var.timezone
      }
      env {
        name  = "ALLOW_SIGNUP"
        value = "false"
      }
      # Keep password login enabled as an admin recovery path
      env {
        name  = "ALLOW_PASSWORD_LOGIN"
        value = "true"
      }

      # ── SMTP (Gmail via App Password) ────────────────────────────────────
      env {
        name  = "SMTP_HOST"
        value = "smtp.gmail.com"
      }
      env {
        name  = "SMTP_PORT"
        value = "587"
      }
      env {
        name  = "SMTP_FROM_NAME"
        value = "Mealie"
      }
      env {
        name  = "SMTP_FROM_EMAIL"
        value = "mike.barretta@gmail.com"
      }
      env {
        name  = "SMTP_USER"
        value = "mike.barretta@gmail.com"
      }
      env {
        name  = "SMTP_AUTH_STRATEGY"
        value = "TLS"
      }
      env {
        name  = "SMTP_PASSWORD_FILE"
        value = "/run/secrets/smtp/password"
      }

      # ── OIDC (Google Sign-In) ─────────────────────────────────────────────
      env {
        name  = "OIDC_AUTH_ENABLED"
        value = "true"
      }
      env {
        name  = "OIDC_CONFIGURATION_URL"
        value = "https://accounts.google.com/.well-known/openid-configuration"
      }
      env {
        name  = "OIDC_CLIENT_ID"
        value = var.oidc_client_id
      }
      env {
        name  = "OIDC_PROVIDER_NAME"
        value = "Google"
      }
      # Auto-redirect to Google sign-in on login page load
      env {
        name  = "OIDC_AUTO_REDIRECT"
        value = "true"
      }
      # Allow new accounts to be created on first Google sign-in.
      # ALLOW_SIGNUP=false still blocks password-based self-registration.
      # New OIDC accounts are non-admin by default and must be promoted manually.
      env {
        name  = "OIDC_SIGNUP_ENABLED"
        value = "true"
      }
      # entry.sh load_secrets() reads OIDC_CLIENT_SECRET from this file path.
      # Resulting file: /run/secrets/oidc/client-secret
      env {
        name  = "OIDC_CLIENT_SECRET_FILE"
        value = "/run/secrets/oidc/client-secret"
      }

      # ── Secret volume mounts ──────────────────────────────────────────────
      volume_mounts {
        name       = "secret-postgres-url"
        mount_path = "/run/secrets/postgres"
      }
      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }
      volume_mounts {
        name       = "secret-oidc-client-secret"
        mount_path = "/run/secrets/oidc"
      }
      volume_mounts {
        name       = "secret-smtp-password"
        mount_path = "/run/secrets/smtp"
      }

      # ── GCS FUSE data volume ──────────────────────────────────────────────
      volume_mounts {
        name       = "mealie-data"
        mount_path = "/app/data"
      }

      # Startup probe — waits 30s before first check to allow the Cloud SQL proxy
      # and GCS FUSE mount to initialize before Mealie attempts DB migrations.
      startup_probe {
        http_get {
          path = "/api/app/about"
          port = 9000
        }
        initial_delay_seconds = 30
        period_seconds        = 10
        failure_threshold     = 12
        timeout_seconds       = 5
      }

      # Liveness probe — restarts container if health check fails 3 times
      liveness_probe {
        http_get {
          path = "/api/app/about"
          port = 9000
        }
        initial_delay_seconds = 0
        period_seconds        = 30
        failure_threshold     = 3
        timeout_seconds       = 5
      }
    }

    # ── Volume definitions ─────────────────────────────────────────────────

    volumes {
      name = "secret-postgres-url"
      secret {
        secret       = google_secret_manager_secret.postgres_url.secret_id
        default_mode = 0444
        items {
          version = "latest"
          path    = "url"
          mode    = 0444
        }
      }
    }

    volumes {
      name = "secret-smtp-password"
      secret {
        secret       = google_secret_manager_secret.smtp_password.secret_id
        default_mode = 0444
        items {
          version = "latest"
          path    = "password"
          mode    = 0444
        }
      }
    }

    volumes {
      name = "cloudsql"
      cloud_sql_instance {
        instances = [google_sql_database_instance.mealie.connection_name]
      }
    }

    volumes {
      name = "secret-oidc-client-secret"
      secret {
        secret       = google_secret_manager_secret.oidc_client_secret.secret_id
        default_mode = 0444
        items {
          version = "latest"
          path    = "client-secret"
          mode    = 0444
        }
      }
    }

    volumes {
      name = "mealie-data"
      gcs {
        bucket    = google_storage_bucket.mealie_data.name
        read_only = false
      }
    }
  }

  depends_on = [
    google_project_service.apis,
    google_sql_database.mealie,
    google_sql_user.mealie,
    google_secret_manager_secret_version.postgres_url,
    google_secret_manager_secret_iam_member.runner_postgres_url,
    google_secret_manager_secret_iam_member.runner_oidc_client_secret,
    google_storage_bucket_iam_member.runner_gcs_data,
  ]
}
