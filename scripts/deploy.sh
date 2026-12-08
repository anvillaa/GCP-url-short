#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TERRAFORM_DIR="$ROOT_DIR/terraform"

PROJECT_ID="url-shortener-sn2026"
REGION="us-central1"
REPO="url-shortener"
TAG="$(git -C "$ROOT_DIR" rev-parse --short HEAD 2>/dev/null || date +%Y%m%d%H%M%S)"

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

echo "==> 1/4 Inicializando Terraform y creando infraestructura base (sin Cloud Run todavía)..."
cd "$TERRAFORM_DIR"
retry terraform init -input=false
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

echo "==> 2/4 Cloud Build no requiere configurar Docker local"

echo "==> 3/4 Construyendo y subiendo imágenes con Cloud Build..."
retry gcloud builds submit \
  --project="${PROJECT_ID}" \
  --tag "${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/backend:${TAG}" \
  "$ROOT_DIR/app/backend"

retry gcloud builds submit \
  --project="${PROJECT_ID}" \
  --tag "${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/frontend:${TAG}" \
  "$ROOT_DIR/app/frontend"

echo "==> 4/4 Desplegando Cloud Run (ya con las imágenes disponibles)..."
cd "$TERRAFORM_DIR"
retry terraform apply -auto-approve -var="image_tag=${TAG}"

echo ""
echo "✅ Despliegue completo. URLs:"
terraform output
