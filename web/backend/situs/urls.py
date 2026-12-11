from django.contrib import admin
from django.urls import path

from daftar_tunggu import views

admin.site.site_header = "Takar: kelola situs"
admin.site.site_title = "Takar"
admin.site.index_title = "Daftar tunggu & pengunjung"

urlpatterns = [
    # Bukan /admin: itu halaman admin server aplikasi Takar.
    path("kelola/", admin.site.urls),
    path("api/daftar-tunggu", views.daftar, name="daftar-tunggu"),
    path("api/kesehatan", views.kesehatan),
    path("", views.beranda, name="beranda"),
]
