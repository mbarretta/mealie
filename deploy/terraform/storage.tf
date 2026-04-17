resource "google_storage_bucket" "mealie_data" {
  name          = "mealie-data-${var.project_id}"
  location      = var.region
  force_destroy = false

  uniform_bucket_level_access = true

  # Versioning protects against accidental overwrites of recipe images
  versioning {
    enabled = true
  }

  # Keep noncurrent versions for 30 days as a recovery window
  lifecycle_rule {
    condition {
      days_since_noncurrent_time = 30
      with_state                 = "ARCHIVED"
    }
    action {
      type = "Delete"
    }
  }
}
