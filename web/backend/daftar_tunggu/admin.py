import csv

from django.contrib import admin
from django.http import HttpResponse

from .models import Pendaftar


def sel_aman(nilai):
    """Cegah CSV injection: isian yang diawali = + - @ dibaca Excel sebagai rumus."""
    teks = str(nilai)
    return "'" + teks if teks[:1] in ("=", "+", "-", "@", "\t", "\r") else teks


@admin.register(Pendaftar)
class PendaftarAdmin(admin.ModelAdmin):
    list_display = ("email", "nama_usaha", "jenis_usaha", "dibuat")
    list_filter = ("jenis_usaha", "dibuat")
    search_fields = ("email", "nama_usaha")
    readonly_fields = ("dibuat",)
    actions = ["unduh_csv"]

    @admin.action(description="Unduh CSV pendaftar terpilih")
    def unduh_csv(self, request, queryset):
        respon = HttpResponse(content_type="text/csv; charset=utf-8")
        respon["Content-Disposition"] = 'attachment; filename="daftar-tunggu-takar.csv"'
        respon.write("\ufeff")  # supaya Excel membaca UTF-8
        tulis = csv.writer(respon)
        tulis.writerow(["email", "nama usaha", "jenis usaha", "mendaftar pada"])
        for p in queryset:
            tulis.writerow([sel_aman(p.email), sel_aman(p.nama_usaha), p.get_jenis_usaha_display(), p.dibuat.isoformat()])
        return respon
