# product_service: API de productos con Django + Docker

**Guía Práctica Semana 14**, Desarrollo de Aplicaciones Web (IS093A), UNCP
**Autora:** Jackeline Vivanco Solano (2022100549I)

API REST de productos (Django 5 + Django REST Framework). Se ejecuta en contenedores con Docker Compose, junto a PostgreSQL 15 en un contenedor separado.

## Arquitectura

```mermaid
flowchart LR
    U[Cliente: Postman / navegador] -- "HTTP localhost:8000 y 8001" --> W1
    U --> W2
    subgraph red_backend [Red interna Docker: backend]
        W1[web réplica 1<br/>Django + gunicorn :8000]
        W2[web réplica 2<br/>Django + gunicorn :8000]
        DB[(db<br/>PostgreSQL 15 :5432)]
        W1 -- "host: db" --> DB
        W2 -- "host: db" --> DB
    end
    DB --- V[(Volumen pgdata)]
```

```
  Host (Windows)                 Red interna "backend"
 ┌──────────────┐   :8000   ┌──────────────────────┐
 │ Postman /    │ ────────► │ web (gunicorn)        │──┐
 │ Navegador    │   :8001   │ web réplica 2         │──┤  host "db":5432
 └──────────────┘ ────────► └──────────────────────┘  ▼
                                    ┌──────────────────────┐
     (sin puerto expuesto) ✗        │ db (PostgreSQL 15)   │── volumen pgdata
                                    └──────────────────────┘
```

## Requisitos

- Docker Desktop con Docker Compose v2
- (Opcional, para la prueba local) Python 3.11+

## Instalación y despliegue

```bash
git clone https://github.com/Jackeline-VS/lab14-docker-django.git
cd lab14-docker-django
copy .env.example .env          # en Linux/Mac: cp .env.example .env  (luego editar valores)

docker compose up -d --build                     # construir y levantar
docker compose exec web python manage.py migrate # crear tablas en PostgreSQL
docker compose exec web python manage.py loaddata products   # datos de ejemplo
docker compose ps                                # ver servicios y estado (healthy)
```

API: http://localhost:8000/api/products/ · Health: http://localhost:8000/health/

### Escalado y monitoreo

```bash
docker compose up -d --scale web=2   # dos réplicas del servicio web (puertos 8000 y 8001)
docker stats --no-stream             # uso de CPU / memoria de cada contenedor
docker compose logs web              # logs de gunicorn y Django
docker compose down                  # detener (los datos siguen en el volumen pgdata)
```

### Prueba local sin Docker (paso 1)

```bash
python -m venv venv
venv\Scripts\activate
pip install -r requirements.txt
python manage.py migrate
python manage.py loaddata products
python manage.py runserver
```

Si no existe `POSTGRES_DB` en el entorno, se usa SQLite. Esto es solo para desarrollo, nunca para producción.

## Pruebas de la API

El archivo `api.http` contiene las peticiones de prueba. Se ejecutan con la extensión **REST Client** de VS Code (botón *Send Request*) y también pueden importarse en Postman.

## Endpoints

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/health/` | Estado del servicio y de la BD (200 si la BD responde, 503 si no) |
| GET | `/api/products/` | Listar productos |
| POST | `/api/products/` | Crear producto |
| GET | `/api/products/{id}/` | Ver un producto |
| PUT / PATCH | `/api/products/{id}/` | Actualizar producto |
| DELETE | `/api/products/{id}/` | Eliminar producto |

Ejemplo de cuerpo para POST:

```json
{ "nombre": "Audífonos HyperX", "precio": "199.90", "stock": 15, "categoria": "Accesorios" }
```

## Decisiones técnicas

1. **Multi-stage build.** La etapa `builder` compila las dependencias como wheels y la etapa `runtime` solo las instala. Así, la imagen final no lleva cachés ni archivos de compilación.
2. **`python:3.11-slim`** como imagen base, para reducir tamaño y superficie de ataque.
3. **Usuario no-root (`app`).** El contenedor no se ejecuta con privilegios de administrador.
4. **Caché de capas.** `requirements.txt` se copia antes que el código, de modo que cambiar el código no reinstala dependencias. Se usa `pip --no-cache-dir`.
5. **`.dockerignore`** excluye `venv/`, `__pycache__/`, `.git/`, `.env` y `db.sqlite3`.
6. **gunicorn** con 2 workers `gthread` (2 hilos cada uno) como servidor WSGI. `runserver` no se usa en el contenedor. `--graceful-timeout 30` permite un apagado ordenado.
7. **Variables de entorno.** Las credenciales están en `.env` (no se versiona) y `.env.example` sirve de plantilla. El YAML no contiene contraseñas.
8. **La BD no expone puertos al host.** Solo es accesible desde la red interna `backend` con el host `db`.
9. **Volumen `pgdata`.** Los datos persisten aunque se eliminen los contenedores.
10. **Health checks.** `/health/` ejecuta `SELECT 1` en la BD. `HEALTHCHECK` (Dockerfile) usa Python porque la imagen slim no trae curl. `pg_isready` en `db` hace que `web` espere a que la BD esté lista (`depends_on: condition: service_healthy`).
11. **Rango de puertos `8000-8001:8000`**, para poder escalar `web` a 2 réplicas sin conflicto de puertos.
12. **Logs a stdout**, que se consultan con `docker compose logs`.
13. **WhiteNoise** sirve los archivos estáticos (CSS/JS de DRF) en producción; `collectstatic` se ejecuta durante el build.

## Problemas encontrados y soluciones

| Problema | Solución |
|---|---|
| Django no conectaba a PostgreSQL usando `localhost` | Dentro de Compose el host es el nombre del servicio: `db` |
| `web` fallaba al iniciar porque Postgres aún no aceptaba conexiones | Healthcheck `pg_isready` + `depends_on` con `service_healthy` |
| `--scale web=2` daba "port is already allocated" | Rango de puertos del host `8000-8001:8000` |
| `HEALTHCHECK` con curl fallaba (no existe en slim) | Comprobación con `python -c` y `urllib` |
| `WORKER TIMEOUT` en los logs por conexiones de precarga del navegador | Workers `gthread` en gunicorn |
| Interfaz de DRF sin estilos y 404 en `/static/` con `DEBUG=False` | WhiteNoise + `collectstatic` en el Dockerfile |
| Docker Desktop: "WSL not installed" en Windows | `wsl --install --no-distribution` y reinicio |
