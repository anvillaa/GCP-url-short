variable "project_id" {
  description = "ID del proyecto de Google Cloud"
  type        = string
  default     = "url-shortener-sn2026"
}

variable "region" {
  description = "Región donde se despliegan los recursos"
  type        = string
  default     = "us-central1"
}

variable "image_tag" {
  description = "Tag de las imágenes de backend y frontend en Artifact Registry"
  type        = string
  default     = "v1"
}
