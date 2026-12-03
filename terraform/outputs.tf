output "frontend_url" {
  description = "URL pública del frontend"
  value       = google_cloud_run_v2_service.frontend.uri
}

output "backend_url" {
  description = "URL pública del backend (uso interno/depuración)"
  value       = google_cloud_run_v2_service.backend.uri
}
