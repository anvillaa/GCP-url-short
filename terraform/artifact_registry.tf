resource "google_artifact_registry_repository" "repo" {
  location      = var.region
  repository_id = "url-shortener"
  format        = "DOCKER"
  project       = var.project_id

  depends_on = [google_project_service.apis]
}
