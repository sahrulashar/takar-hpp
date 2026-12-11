import json

from django.core.cache import cache
from django.test import TestCase, override_settings

from .models import Pendaftar


@override_settings(DEBUG=True)
class DaftarTungguTest(TestCase):
    def setUp(self):
        cache.clear()

    def kirim(self, data, **header):
        return self.client.post("/api/daftar-tunggu", json.dumps(data), content_type="application/json", **header)

    def test_daftar_berhasil_dan_dirapikan(self):
        r = self.kirim({"email": "  Ayu@Contoh.ID ", "nama_usaha": "Geprek Ayu", "jenis_usaha": "makanan"})
        self.assertEqual(r.status_code, 200)
        p = Pendaftar.objects.get()
        self.assertEqual(p.email, "ayu@contoh.id")
        self.assertEqual(p.jenis_usaha, "makanan")

    def test_email_kembar_tidak_bocor(self):
        self.kirim({"email": "a@contoh.id"})
        r = self.kirim({"email": "a@contoh.id"})
        self.assertEqual(r.status_code, 200)
        self.assertEqual(Pendaftar.objects.count(), 1)

    def test_email_salah_ditolak(self):
        r = self.kirim({"email": "bukan-email"})
        self.assertEqual(r.status_code, 400)
        self.assertEqual(Pendaftar.objects.count(), 0)

    def test_jenis_tidak_dikenal_dikosongkan(self):
        self.kirim({"email": "b@contoh.id", "jenis_usaha": "<script>"})
        self.assertEqual(Pendaftar.objects.get().jenis_usaha, "")

    def test_kolom_jebakan_tidak_disimpan(self):
        r = self.kirim({"email": "bot@contoh.id", "situs": "http://spam"})
        self.assertEqual(r.status_code, 200)
        self.assertEqual(Pendaftar.objects.count(), 0)

    def test_batas_per_ip(self):
        for i in range(5):
            self.kirim({"email": f"c{i}@contoh.id"}, HTTP_CF_CONNECTING_IP="1.2.3.4")
        r = self.kirim({"email": "c9@contoh.id"}, HTTP_CF_CONNECTING_IP="1.2.3.4")
        self.assertEqual(r.status_code, 429)
        r = self.kirim({"email": "d@contoh.id"}, HTTP_CF_CONNECTING_IP="5.6.7.8")
        self.assertEqual(r.status_code, 200)

    def test_get_ditolak(self):
        self.assertEqual(self.client.get("/api/daftar-tunggu").status_code, 405)

    def test_csrf_wajib(self):
        from django.test import Client

        c = Client(enforce_csrf_checks=True)
        r = c.post("/api/daftar-tunggu", json.dumps({"email": "e@contoh.id"}), content_type="application/json")
        self.assertEqual(r.status_code, 403)
