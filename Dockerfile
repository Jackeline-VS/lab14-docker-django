# syntax=docker/dockerfile:1
# =========================================================
# Etapa 1: builder -> compila las dependencias como wheels
# =========================================================
FROM python:3.11-slim AS builder

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /build

# Se copia SOLO requirements.txt primero: si el código cambia pero las
# dependencias no, Docker reutiliza esta capa desde la caché.
COPY requirements.txt .
RUN pip wheel --no-cache-dir --wheel-dir /wheels -r requirements.txt

# =========================================================
# Etapa 2: runtime -> imagen final ligera, sin herramientas de build
# =========================================================
FROM python:3.11-slim AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

# Usuario sin privilegios (nunca correr como root)
RUN groupadd --system app && useradd --system --gid app --no-create-home app

WORKDIR /app

# Solo se traen los wheels ya construidos desde la etapa builder
COPY --from=builder /wheels /wheels
RUN pip install --no-cache-dir /wheels/* && rm -rf /wheels

# Código de la aplicación, propiedad del usuario no-root
COPY --chown=app:app . .

RUN python manage.py collectstatic --noinput

USER app

EXPOSE 8000

# IA: la imagen slim no trae curl para el HEALTHCHECK → Solución manual:
# se usa Python (ya instalado) con urllib; urlopen lanza error si /health/ devuelve 503.
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/health/', timeout=4).status == 200 else 1)"

# Servidor de producción (gunicorn), nunca runserver dentro del contenedor.
# --graceful-timeout permite terminar las peticiones en curso al detener el contenedor.
CMD ["gunicorn", "product_service.wsgi:application", \
     "--bind", "0.0.0.0:8000", \
    "--workers", "2", \
     "--worker-class", "gthread", \
     "--threads", "2", \
     "--worker-tmp-dir", "/dev/shm", \
     "--access-logfile", "-", \
     "--error-logfile", "-", \
     "--graceful-timeout", "30"]
