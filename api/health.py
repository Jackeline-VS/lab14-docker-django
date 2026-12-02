"""Endpoint /health/: responde 200 solo si la base de datos contesta; si no, 503."""
import logging
import socket
import time

from django.db import connection
from django.http import JsonResponse

logger = logging.getLogger(__name__)


def health_check(request):
    inicio = time.monotonic()
    try:
        with connection.cursor() as cursor:
            cursor.execute("SELECT 1")
            cursor.fetchone()
        db_status, http_status = "up", 200
    except Exception as exc:  # cualquier fallo de conexión cuenta como DB caída
        logger.error("Health check: la base de datos no responde: %s", exc)
        db_status, http_status = "down", 503

    return JsonResponse(
        {
            "status": "ok" if http_status == 200 else "error",
            "database": db_status,
            "engine": connection.vendor,
            "container": socket.gethostname(),  # muestra qué réplica respondió al escalar
            "response_ms": round((time.monotonic() - inicio) * 1000, 2),
        },
        status=http_status,
    )
