# Landing page Takar: React (Vite) dibuild, lalu disajikan Django + Gunicorn.

FROM node:22-alpine AS frontend
WORKDIR /app
COPY frontend/package.json frontend/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY frontend/ ./
RUN npm run build

FROM python:3.13-slim
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    DJANGO_DATA_DIR=/data \
    TAKAR_FRONTEND_DIST=/app/frontend/dist
WORKDIR /app/backend
COPY backend/requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt
COPY backend/ ./
COPY --from=frontend /app/dist /app/frontend/dist
RUN DJANGO_SECRET_KEY=hanya-untuk-build python manage.py collectstatic --noinput --ignore index.html \
 && useradd --system --uid 10001 --no-create-home situs \
 && mkdir /data && chown situs /data
USER situs
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:8000/api/kesehatan', timeout=4)"
# Satu proses (beberapa thread): batas kiriman formulir per IP disimpan di memori proses.
CMD ["sh", "-c", "python manage.py migrate --noinput && exec gunicorn situs.wsgi -b 0.0.0.0:8000 --workers 1 --threads 4 --no-control-socket --access-logfile -"]
