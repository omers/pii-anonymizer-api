output "service_url" {
  description = "Public URL of the Cloud Run service."
  value       = google_cloud_run_v2_service.this.uri
}

output "image" {
  description = "Image the service is deployed from."
  value       = local.image
}

output "repository_url" {
  description = "Artifact Registry repo to push images to."
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.this.repository_id}"
}

output "service_account" {
  description = "Runtime service account email."
  value       = google_service_account.run.email
}
