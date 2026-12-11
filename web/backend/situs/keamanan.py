"""Lapisan keamanan tambahan untuk situs landing page."""

from django.core.cache import cache
from django.http import HttpResponse

# Login halaman kelola: paling banyak sekian percobaan per IP per jendela waktu.
BATAS_LOGIN = 10
JENDELA_LOGIN = 15 * 60


def ip_pengunjung(request):
    """IP asli pengunjung. Di belakang Cloudflare Tunnel ada di CF-Connecting-IP (Cloudflare
    menimpa header ini, jadi tidak bisa dipalsukan dari luar; container tidak membuka port
    ke internet). Tanpa tunnel (pengembangan): REMOTE_ADDR."""
    return request.headers.get("CF-Connecting-IP") or request.META.get("REMOTE_ADDR", "")


class KeamananTambahanMiddleware:
    """- Permissions-Policy: matikan API browser yang tidak dipakai situs ini.
    - Batasi percobaan login /kelola/ per IP (Django admin tidak punya batas sendiri)."""

    KEBIJAKAN = "camera=(), microphone=(), geolocation=(), payment=(), usb=(), interest-cohort=()"

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        if request.method == "POST" and request.path == "/kelola/login/":
            kunci = f"login-kelola:{ip_pengunjung(request)}"
            jumlah = cache.get(kunci, 0)
            if jumlah >= BATAS_LOGIN:
                return HttpResponse(
                    "Terlalu banyak percobaan masuk. Coba lagi 15 menit lagi.",
                    status=429,
                    content_type="text/plain; charset=utf-8",
                )
            cache.set(kunci, jumlah + 1, JENDELA_LOGIN)
        respon = self.get_response(request)
        respon.setdefault("Permissions-Policy", self.KEBIJAKAN)
        return respon
