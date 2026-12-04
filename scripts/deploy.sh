#!/usr/bin/env bash
set -euo pipefail

PROJECT_ID="url-shortener-sn2026"
REGION="us-central1"
REPO="url-shortener"
TAG="v1"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TERRAFORM_DIR="$ROOT_DIR/terraform"

MAX_ATTEMPTS=3

# Reintenta un comando hasta MAX_ATTEMPTS veces, con una pausa entre intentos.
retry() {
  local attempt=1
  until "$@"; do
    if [ "$attempt" -ge "$MAX_ATTEMPTS" ]; then
      echo "❌ El comando falló después de $MAX_ATTEMPTS intentos: $*"
      return 1
    fi
    echo "⚠️  Falló (intento $attempt de $MAX_ATTEMPTS). Reintentando en 10 segundos..."
    sleep 10
    attempt=$((attempt + 1))
  done
}

echo "==> 1/4 Creando infraestructura base (sin Cloud Run todavía)..."
cd "$TERRAFORM_DIR"
retry terraform apply -auto-approve \
  -target=google_project_service.apis \
  -target=google_sql_database_instance.main \
  -target=google_sql_database.shortener \
  -target=google_sql_user.shortener \
  -target=google_secret_manager_secret.db_password \
  -target=google_secret_manager_secret_version.db_password \
  -target=google_secret_manager_secret.shared_secret \
  -target=google_secret_manager_secret_version.shared_secret \
  -target=google_artifact_registry_repository.repo \
  -target=google_secret_manager_secret_iam_member.db_password_accessor \
  -target=google_secret_manager_secret_iam_member.shared_secret_accessor \
  -target=google_project_iam_member.evaluator_viewer \
  -target=google_project_iam_member.evaluator_deleter

echo "==> 2/4 Autenticando Docker con Artifact Registry..."
retry gcloud auth configure-docker "${REGION}-docker.pkg.dev" --quiet

echo "==> 3/4 Construyendo y subiendo imágenes..."
retry docker build -t "${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/backend:${TAG}" "$ROOT_DIR/app/backend"
retry docker push "${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/backend:${TAG}"

retry docker build -t "${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/frontend:${TAG}" "$ROOT_DIR/app/frontend"
retry docker push "${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/frontend:${TAG}"

echo "==> 4/4 Desplegando Cloud Run (ya con las imágenes disponibles)..."
cd "$TERRAFORM_DIR"
retry terraform apply -auto-approve

echo ""
echo "✅ Despliegue completo. URLs:"
terraform output
