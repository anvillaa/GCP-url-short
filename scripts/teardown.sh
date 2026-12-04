#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TERRAFORM_DIR="$ROOT_DIR/terraform"

MAX_ATTEMPTS=3
ATTEMPT=1

cd "$TERRAFORM_DIR"

echo "==> Destruyendo toda la infraestructura..."

while [ "$ATTEMPT" -le "$MAX_ATTEMPTS" ]; do
  echo "--- Intento $ATTEMPT de $MAX_ATTEMPTS ---"

  if terraform destroy -auto-approve; then
    echo ""
    echo "✅ Infraestructura destruida. No se está generando ningún costo."
    exit 0
  fi

  echo "⚠️  El destroy falló (probablemente la condición de carrera conocida al borrar el usuario de Cloud SQL)."

  if [ "$ATTEMPT" -lt "$MAX_ATTEMPTS" ]; then
    echo "Esperando 15 segundos antes de reintentar..."
    sleep 15
  fi

  ATTEMPT=$((ATTEMPT + 1))
done

echo ""
echo "❌ El destroy falló después de $MAX_ATTEMPTS intentos."
echo "Revisa el error manualmente, o intenta borrar la instancia de Cloud SQL a mano:"
echo "  gcloud sql instances delete url-shortener-db --project=url-shortener-sn2026"
exit 1
