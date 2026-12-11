"""Pengaturan situs landing page Takar.

Semua yang berbeda antara komputer pengembang dan VPS dibaca dari environment:
- DJANGO_SECRET_KEY      wajib di produksi (DJANGO_DEBUG kosong)
- DJANGO_DEBUG           "1" hanya untuk pengembangan
- DJANGO_ALLOWED_HOSTS   dipisah koma, mis. "takar-web.sahrulashar.site"
- DJANGO_DATA_DIR        folder database SQLite (di Docker: volume /data)
- TAKAR_ALAMAT_APP       alamat server aplikasi Takar (link privasi/syarat)
"""

import os
from pathlib import Path

from django.utils.csp import CSP

BASE_DIR = Path(__file__).resolve().parent.parent

DEBUG = os.environ.get("DJANGO_DEBUG") == "1"
SECRET_KEY = os.environ.get("DJANGO_SECRET_KEY") or ("dev-saja-jangan-dipakai" if DEBUG else "")
if not SECRET_KEY:
    raise RuntimeError("DJANGO_SECRET_KEY wajib diisi")

ALLOWED_HOSTS = [h.strip() for h in os.environ.get("DJANGO_ALLOWED_HOSTS", "localhost,127.0.0.1").split(",") if h.strip()]
CSRF_TRUSTED_ORIGINS = [f"https://{h}" for h in ALLOWED_HOSTS if h not in ("localhost", "127.0.0.1")]

INSTALLED_APPS = [
    "django.contrib.admin",
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",
    "daftar_tunggu",
]

MIDDLEWARE = [
    "django.middleware.security.SecurityMiddleware",
    "django.middleware.csp.ContentSecurityPolicyMiddleware",
    "situs.keamanan.KeamananTambahanMiddleware",
    "whitenoise.middleware.WhiteNoiseMiddleware",
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
]

ROOT_URLCONF = "situs.urls"
WSGI_APPLICATION = "situs.wsgi.application"

# Hasil build React (frontend/dist) disajikan Django: index.html sebagai template,
# file JS/CSS lewat WhiteNoise.
FRONTEND_DIST = Path(os.environ.get("TAKAR_FRONTEND_DIST", BASE_DIR.parent / "frontend" / "dist"))

TEMPLATES = [
    {
        "BACKEND": "django.template.backends.django.DjangoTemplates",
        "DIRS": [FRONTEND_DIST],
        "APP_DIRS": True,
        "OPTIONS": {
            "context_processors": [
                "django.template.context_processors.request",
                "django.contrib.auth.context_processors.auth",
                "django.contrib.messages.context_processors.messages",
            ],
        },
    },
]

DATA_DIR = Path(os.environ.get("DJANGO_DATA_DIR", BASE_DIR))
DATABASES = {
    "default": {
        "ENGINE": "django.db.backends.sqlite3",
        "NAME": DATA_DIR / "db.sqlite3",
    }
}

AUTH_PASSWORD_VALIDATORS = [
    {"NAME": "django.contrib.auth.password_validation.UserAttributeSimilarityValidator"},
    {"NAME": "django.contrib.auth.password_validation.MinimumLengthValidator", "OPTIONS": {"min_length": 12}},
    {"NAME": "django.contrib.auth.password_validation.CommonPasswordValidator"},
    {"NAME": "django.contrib.auth.password_validation.NumericPasswordValidator"},
]

LANGUAGE_CODE = "id"
TIME_ZONE = "Asia/Jakarta"
USE_I18N = True
USE_TZ = True

STATIC_URL = "/static/"
STATIC_ROOT = BASE_DIR / "staticfiles"
# Vite dibuild dengan base "/static/", jadi semua isi dist/ (assets/, ikon, gambar OG)
# disajikan di /static/... .
STATICFILES_DIRS = [FRONTEND_DIST] if FRONTEND_DIST.exists() else []
STORAGES = {
    "default": {"BACKEND": "django.core.files.storage.FileSystemStorage"},
    "staticfiles": {
        "BACKEND": "whitenoise.storage.CompressedStaticFilesStorage"
        if not DEBUG
        else "django.contrib.staticfiles.storage.StaticFilesStorage"
    },
}

DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

# Formulir di situs ini kecil; tolak kiriman besar sebelum dibaca.
DATA_UPLOAD_MAX_MEMORY_SIZE = 256 * 1024

# Sesi halaman kelola berakhir setelah 12 jam.
SESSION_COOKIE_AGE = 12 * 60 * 60

# Semua skrip, gaya, dan huruf disajikan dari situs ini sendiri (tanpa CDN), kecuali
# Cloudflare Web Analytics yang disisipkan Cloudflare sendiri ke halaman.
# 'unsafe-inline' hanya untuk atribut style (dipakai halaman /kelola/ bawaan Django).
SECURE_CSP = {
    "default-src": [CSP.SELF],
    "script-src": [CSP.SELF, "https://static.cloudflareinsights.com"],
    "style-src": [CSP.SELF, CSP.UNSAFE_INLINE],
    "img-src": [CSP.SELF, "data:"],
    "font-src": [CSP.SELF],
    "connect-src": [CSP.SELF, "https://cloudflareinsights.com"],
    "object-src": [CSP.NONE],
    "base-uri": [CSP.SELF],
    "form-action": [CSP.SELF],
    "frame-ancestors": [CSP.NONE],
}

CACHES = {"default": {"BACKEND": "django.core.cache.backends.locmem.LocMemCache"}}

TAKAR_ALAMAT_APP = os.environ.get("TAKAR_ALAMAT_APP", "https://takar.sahrulashar.site").rstrip("/")

# Di belakang Cloudflare Tunnel: HTTPS diputus di Cloudflare, cloudflared meneruskan
# X-Forwarded-Proto. IP asli pengunjung ada di CF-Connecting-IP.
if not DEBUG:
    SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")
    # http:// dialihkan ke https:// (kecuali cek kesehatan Docker dari dalam container).
    SECURE_SSL_REDIRECT = True
    SECURE_REDIRECT_EXEMPT = [r"^api/kesehatan$"]
    # Browser hanya memakai HTTPS untuk alamat ini selama 1 tahun (subdomain lain tidak ikut).
    SECURE_HSTS_SECONDS = 31536000
    # includeSubDomains/preload sengaja tidak dipakai: sahrulashar.site juga dipakai
    # proyek lain yang mungkin belum semuanya HTTPS.
    SILENCED_SYSTEM_CHECKS = ["security.W005", "security.W021"]
    SESSION_COOKIE_SECURE = True
    CSRF_COOKIE_SECURE = True
    SECURE_CONTENT_TYPE_NOSNIFF = True
    SECURE_REFERRER_POLICY = "strict-origin-when-cross-origin"
    X_FRAME_OPTIONS = "DENY"

LOGGING = {
    "version": 1,
    "disable_existing_loggers": False,
    "handlers": {"console": {"class": "logging.StreamHandler"}},
    "root": {"handlers": ["console"], "level": "INFO"},
}
