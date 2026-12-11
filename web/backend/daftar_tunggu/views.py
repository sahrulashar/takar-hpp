import json

from django.conf import settings
from django.core.cache import cache
from django.core.exceptions import ValidationError
from django.core.validators import validate_email
from django.db import IntegrityError, transaction
from django.http import JsonResponse
from django.shortcuts import render
from django.views.decorators.csrf import ensure_csrf_cookie
from django.views.decorators.http import require_GET, require_POST

from .models import Pendaftar

BATAS_PER_JAM = 5


def _ip(request):
    # Di belakang Cloudflare Tunnel IP asli ada di CF-Connecting-IP; tanpa tunnel
    # (pengembangan) header itu tidak ada dan REMOTE_ADDR yang dipakai.
    return request.headers.get("CF-Connecting-IP") or request.META.get("REMOTE_ADDR", "")


def _galat(pesan, status=400):
    return JsonResponse({"ok": False, "pesan": pesan}, status=status)


@require_GET
@ensure_csrf_cookie
def beranda(request):
    return render(request, "index.html", {"alamat_app": settings.TAKAR_ALAMAT_APP})


@require_GET
def kesehatan(request):
    return JsonResponse({"status": "ok"})


@require_POST
def daftar(request):
    try:
        data = json.loads(request.body or b"{}")
    except (ValueError, UnicodeDecodeError):
        return _galat("Data tidak terbaca.")
    if not isinstance(data, dict):
        return _galat("Data tidak terbaca.")

    # Kolom jebakan: manusia tidak melihatnya, bot biasanya mengisi semua kolom.
    if str(data.get("situs") or "").strip():
        return JsonResponse({"ok": True, "pesan": "Terima kasih! Kami kabari saat Takar rilis."})

    kunci = f"daftar:{_ip(request)}"
    jumlah = cache.get(kunci, 0)
    if jumlah >= BATAS_PER_JAM:
        return _galat("Terlalu banyak percobaan. Coba lagi nanti.", 429)
    cache.set(kunci, jumlah + 1, 3600)

    email = str(data.get("email") or "").strip().lower()
    try:
        validate_email(email)
    except ValidationError:
        return _galat("Alamat email belum benar.")
    if len(email) > 254:
        return _galat("Alamat email terlalu panjang.")

    nama_usaha = str(data.get("nama_usaha") or "").strip()[:80]
    jenis = str(data.get("jenis_usaha") or "").strip()
    if jenis not in dict(Pendaftar.JENIS_USAHA):
        jenis = ""

    # Sudah terdaftar: jawaban sama seperti pendaftar baru, supaya daftar email tidak
    # bisa ditebak dari luar.
    try:
        with transaction.atomic():
            Pendaftar.objects.get_or_create(
                email=email, defaults={"nama_usaha": nama_usaha, "jenis_usaha": jenis}
            )
    except IntegrityError:
        pass  # dua kiriman bersamaan untuk email yang sama
    return JsonResponse({"ok": True, "pesan": "Terima kasih! Kami kabari saat Takar rilis."})
