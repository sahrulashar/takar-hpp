from django.db import models


class Pendaftar(models.Model):
    """Orang yang ingin dikabari saat Takar rilis di Google Play."""

    JENIS_USAHA = [
        ("makanan", "Makanan"),
        ("minuman", "Minuman / kopi"),
        ("kue", "Kue & roti"),
        ("katering", "Katering"),
        ("lainnya", "Lainnya"),
    ]

    email = models.EmailField("email", unique=True)
    nama_usaha = models.CharField("nama usaha", max_length=80, blank=True)
    jenis_usaha = models.CharField("jenis usaha", max_length=20, choices=JENIS_USAHA, blank=True)
    dibuat = models.DateTimeField("mendaftar pada", auto_now_add=True)

    class Meta:
        verbose_name = "pendaftar"
        verbose_name_plural = "pendaftar"
        ordering = ["-dibuat"]

    def __str__(self):
        return self.email
