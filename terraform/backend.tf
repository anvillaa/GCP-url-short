terraform {
  backend "gcs" {
    bucket = "url-shortener-sn2026-tfstate"
    prefix = "terraform/state"
  }
}
