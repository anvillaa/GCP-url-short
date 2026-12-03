data "google_project" "project" {
  project_id = var.project_id
}

locals {
  cloud_run_sa = "serviceAccount:${data.google_project.project.number}-compute@developer.gserviceaccount.com"
}

resource "google_secret_manager_secret_iam_member" "db_password_accessor" {
  secret_id = google_secret_manager_secret.db_password.secret_id
  project   = var.project_id
  role      = "roles/secretmanager.secretAccessor"
  member    = local.cloud_run_sa
}

resource "google_secret_manager_secret_iam_member" "shared_secret_accessor" {
  secret_id = google_secret_manager_secret.shared_secret.secret_id
  project   = var.project_id
  role      = "roles/secretmanager.secretAccessor"
  member    = local.cloud_run_sa
}

resource "google_project_iam_member" "evaluator_viewer" {
  project = var.project_id
  role    = "roles/viewer"
  member  = "user:vdrestrepot@unal.edu.co"
}

resource "google_project_iam_member" "evaluator_deleter" {
  project = var.project_id
  role    = "roles/resourcemanager.projectDeleter"
  member  = "user:vdrestrepot@unal.edu.co"
}
