# terraform/

Infraestructura como código del acortador de enlaces. Aquí se describe **qué hay en cada archivo, por qué y
en qué orden se crea**, para que cualquiera (incluido tú en el futuro) entienda el proyecto sin tener que leer
los `.tf` de arriba a abajo.

> Todo recurso que no esté declarado en esta carpeta no existe para la evaluación. Los únicos pasos manuales
> permitidos son los de la sección 4 del `README.md` principal: crear el proyecto con facturación y crear el
> bucket del *state*.

## Arquitectura desplegada

```mermaid
flowchart LR
    user(["Usuario"]) -->|HTTPS| fe["Cloud Run<br/>frontend"]
    fe -->|"HTTPS + X-Shared-Secret"| be["Cloud Run<br/>backend"]
    be -->|"socket /cloudsql<br/>usuario + contraseña"| sql[("Cloud SQL<br/>PostgreSQL 15")]
    be -.->|value_source| sm[("Secret Manager<br/>db-password, shared-secret")]
    fe -.->|value_source| sm
```

- **Frontend** y **backend**: dos servicios de Cloud Run v2, públicos (`allUsers` → `roles/run.invoker`) porque
  el navegador habla con el frontend y este con el backend usando el secreto compartido.
- **Base de datos**: Cloud SQL PostgreSQL 15, tamaño mínimo (`db-f1-micro`).
- **Secretos**: `db-password` y `shared-secret` viven en Secret Manager y se inyectan como `value_source`; no
  aparecen como texto plano en Cloud Run ni en el repositorio.

## Mapa de archivos

| Archivo | Qué define | Depende de |
|---|---|---|
| `provider.tf` | Versiones de Terraform/providers y el provider `google` (proyecto y región) | — |
| `backend.tf` | *State* remoto en GCS | Bucket precreado a mano |
| `variables.tf` | `project_id`, `region`, `image_tag` | — |
| `apis.tf` | Habilita las APIs necesarias (`run`, `sqladmin`, `secretmanager`, `artifactregistry`, `cloudbuild`, …) | — |
| `artifact_registry.tf` | Repositorio Docker `url-shortener` | `google_project_service.apis` |
| `secrets.tf` | Secretos `db-password` y `shared-secret` + sus versiones | `google_project_service.apis` |
| `sql.tf` | Instancia, base de datos y usuario de Cloud SQL | `google_project_service.apis` |
| `iam.tf` | Cuenta de servicio de Cloud Run, acceso a secretos y roles del evaluador | `data.google_project` |
| `cloud_run.tf` | Servicios `backend` y `frontend`, su red y sus variables de entorno | APIs, secretos, IAM de secretos |
| `outputs.tf` | `frontend_url` y `backend_url` | — |

## Orden de creación (grafo de dependencias)

1. **APIs** (`apis.tf`): todo lo demás depende de que estén habilitadas. Por eso casi todos los recursos llevan
   `depends_on = [google_project_service.apis]`.
2. **Recursos base**: Artifact Registry, Secret Manager (secretos + versiones) y Cloud SQL (instancia, base,
   usuario). Son independientes entre sí y pueden crearse en paralelo.
3. **IAM de secretos** (`iam.tf`): permite a la cuenta de servicio de Cloud Run leer `db-password` y
   `shared-secret`.
4. **Cloud Run** (`cloud_run.tf`): necesita las imágenes ya publicadas, las APIs, los secretos y sus permisos.

> ⚠️ Las **imágenes Docker no las construye Terraform**. `image_tag` solo apunta a una etiqueta existente en
> Artifact Registry. Por eso `scripts/deploy.sh` hace el `apply` base, publica las imágenes con Cloud Build y
> luego un segundo `apply` con el tag del commit. Un `terraform apply` a secas fallaría si la imagen no existe.

## Variables

| Variable | Default | Uso |
|---|---|---|
| `project_id` | `url-shortener-sn2026` | Proyecto donde se crea todo |
| `region` | `us-central1` | Región de Cloud Run, Cloud SQL y Artifact Registry |
| `image_tag` | `v1` | Etiqueta de las imágenes `backend`/`frontend` |

## State remoto

`backend.tf` guarda el *state* en `gs://url-shortener-sn2026-tfstate/terraform/state`. El bucket se crea a mano
(Terraform no puede crear el bucket que él mismo necesita) y **nunca debe ser público**: el *state* puede
contener valores sensibles en texto plano (por ejemplo, contraseñas generadas por `random_password`).

> Si `terraform init`/`plan` falla con `403 UserProjectAccountProblem` («billing account ... closed»), no es un
> problema del código: la cuenta de facturación del proyecto dueño del bucket está cerrada. Reactívala antes de
> continuar.

## Decisiones de diseño

- **Cloud Run v2** para frontend y backend: escalan a cero (`min_instance_count = 0`) y solo pagan por uso, ideal
  para un ejercicio y para evitar costos cuando no hay tráfico.
- **Cloud SQL `db-f1-micro`**: la instancia más pequeña; suficiente para la carga del proyecto.
- **Conexión por socket Unix** (`/cloudsql/<connection_name>` montado como volumen): evita exponer la base de
  datos y no requiere un conector de VPC (`vpc_access.connector = null`).
- **Secretos como `value_source`**: Cloud Run resuelve `DB_PASSWORD` y `SHARED_SECRET` desde Secret Manager en
  tiempo de ejecución; el mismo `shared-secret` se comparte entre frontend y backend.
- **Cuenta de servicio por defecto de Compute** para Cloud Run, a la que se le concede solo
  `roles/secretmanager.secretAccessor` sobre los dos secretos.
- **Acceso del evaluador acotado**: únicamente `roles/viewer` y `roles/resourcemanager.projectDeleter` para
  `vdrestrepot@unal.edu.co`, como exige la sección 5 del README principal.

## Uso

```bash
cd terraform
terraform init          # descarga providers y conecta al backend GCS
terraform plan
terraform apply
terraform output        # frontend_url, backend_url
terraform destroy       # borra toda la infraestructura
```

Para el ciclo completo (incluida la construcción de imágenes) usa los scripts de la raíz:

```bash
./scripts/deploy.sh     # infraestructura base + imágenes en Cloud Build + Cloud Run
./scripts/teardown.sh   # destroy con reintentos ante la condición de carrera de Cloud SQL
```

Requisitos: `gcloud`, `terraform >= 1.9` y `docker` (opcional, para probar localmente), autenticados con
`gcloud auth login` y `gcloud auth application-default login` contra el proyecto `url-shortener-sn2026`.
