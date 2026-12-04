locals {
  image = coalesce(
    var.image,
    "${var.region}-docker.pkg.dev/${var.project_id}/${var.repository_id}/${var.service_name}:${var.image_tag}"
  )

  app_secret_names = var.create_app_secrets ? toset(["ANONYMIZER_ENCRYPT_KEY", "ANONYMIZER_HASH_SALT"]) : toset([])
}

# ---------------------------------------------------------------------------
# APIs
# ---------------------------------------------------------------------------
resource "google_project_service" "services" {
  for_each = toset([
    "run.googleapis.com",
    "artifactregistry.googleapis.com",
    "cloudbuild.googleapis.com",
    "secretmanager.googleapis.com",
    "iam.googleapis.com",
  ])

  service            = each.value
  disable_on_destroy = false
}

# ---------------------------------------------------------------------------
# Container registry
# ---------------------------------------------------------------------------
resource "google_artifact_registry_repository" "this" {
  location      = var.region
  repository_id = var.repository_id
  format        = "DOCKER"
  description   = "Images for ${var.service_name}"

  depends_on = [google_project_service.services]
}

# ---------------------------------------------------------------------------
# Runtime identity (least privilege: only reads its own secrets)
# ---------------------------------------------------------------------------
resource "google_service_account" "run" {
  account_id   = substr("${var.service_name}-run", 0, 30)
  display_name = "Cloud Run runtime SA for ${var.service_name}"

  depends_on = [google_project_service.services]
}

# ---------------------------------------------------------------------------
# App secrets (encrypt key must be 128/192/256-bit -> 32 chars = AES-256)
# ---------------------------------------------------------------------------
resource "random_password" "encrypt_key" {
  count   = var.create_app_secrets ? 1 : 0
  length  = 32
  special = false
}

resource "random_password" "hash_salt" {
  count   = var.create_app_secrets ? 1 : 0
  length  = 32
  special = false
}

resource "google_secret_manager_secret" "app" {
  for_each  = local.app_secret_names
  secret_id = "${var.service_name}-${lower(replace(each.key, "_", "-"))}"

  replication {
    auto {}
  }

  depends_on = [google_project_service.services]
}

resource "google_secret_manager_secret_version" "app" {
  for_each = google_secret_manager_secret.app
  secret   = each.value.id
  secret_data = (
    each.key == "ANONYMIZER_ENCRYPT_KEY"
    ? random_password.encrypt_key[0].result
    : random_password.hash_salt[0].result
  )
}

resource "google_secret_manager_secret_iam_member" "run_access" {
  for_each  = google_secret_manager_secret.app
  secret_id = each.value.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.run.email}"
}

# ---------------------------------------------------------------------------
# Cloud Run service
# ---------------------------------------------------------------------------
resource "google_cloud_run_v2_service" "this" {
  name                = var.service_name
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = var.deletion_protection

  template {
    service_account                  = google_service_account.run.email
    timeout                          = var.request_timeout
    max_instance_request_concurrency = var.concurrency

    scaling {
      min_instance_count = var.min_instances
      max_instance_count = var.max_instances
    }

    containers {
      image = local.image

      ports {
        container_port = 8000
      }

      resources {
        limits = {
          cpu    = var.cpu
          memory = var.memory
        }
        cpu_idle          = true
        startup_cpu_boost = true
      }

      dynamic "env" {
        for_each = var.app_env
        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = google_secret_manager_secret.app
        content {
          name = env.key
          value_source {
            secret_key_ref {
              secret  = env.value.secret_id
              version = "latest"
            }
          }
        }
      }

      # Model load happens in the FastAPI lifespan before the port opens;
      # allow up to ~2 minutes for the first boot.
      startup_probe {
        http_get {
          path = "/health"
        }
        initial_delay_seconds = 5
        period_seconds        = 5
        timeout_seconds       = 3
        failure_threshold     = 24
      }

      liveness_probe {
        http_get {
          path = "/health"
        }
        period_seconds    = 30
        timeout_seconds   = 5
        failure_threshold = 3
      }
    }
  }

  traffic {
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
    percent = 100
  }

  depends_on = [
    google_project_service.services,
    google_secret_manager_secret_version.app,
    google_secret_manager_secret_iam_member.run_access,
  ]
}

# ---------------------------------------------------------------------------
# Public access
# ---------------------------------------------------------------------------
resource "google_cloud_run_v2_service_iam_member" "public" {
  name     = google_cloud_run_v2_service.this.name
  location = google_cloud_run_v2_service.this.location
  role     = "roles/run.invoker"
  member   = "allUsers"
}
