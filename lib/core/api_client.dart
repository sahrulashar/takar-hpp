import 'dart:convert';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:http/http.dart' as http;

/// Alamat server Takar produksi (bawaan build rilis / Play Store).
const String alamatProduksi = 'https://takar.sahrulashar.site';

/// Alamat server Takar.
///
/// Build rilis: [alamatProduksi]. Build debug: `http://127.0.0.1:8080`, untuk
/// pengembangan: HP tersambung USB dan port diteruskan ke PC dengan
/// `adb reverse tcp:8080 tcp:8080`.
/// Ganti saat build: `flutter run --dart-define=API_URL=https://api.contoh.id`.
const String alamatServer = String.fromEnvironment(
  'API_URL',
  defaultValue: kReleaseMode ? alamatProduksi : 'http://127.0.0.1:8080',
);

/// Error dari server (format `{"kode": "...", "pesan": "..."}`) atau gangguan koneksi.
/// `pesan` sudah berbahasa Indonesia dan siap ditampilkan di SnackBar.
class ApiException implements Exception {
  ApiException(this.kode, this.pesan);

  final String kode;
  final String pesan;

  @override
  String toString() => pesan;
}

/// Boleh memakai `http` (tanpa enkripsi) hanya ke alamat di jaringan sendiri:
/// localhost, IP privat (192.168.x, 10.x, 172.16–31.x), nama tanpa titik, atau
/// nama berakhiran .lan / .local / .home.arpa / .internal.
/// Server di internet wajib `https`, supaya token & data tidak bisa disadap.
bool alamatAman(String alamat) {
  final uri = Uri.tryParse(alamat);
  if (uri == null || uri.host.isEmpty) return false;
  if (uri.scheme == 'https') return true;
  if (uri.scheme != 'http') return false;
  final host = uri.host.toLowerCase();
  if (host == 'localhost' ||
      host == '::1' ||
      (!host.contains('.') && !host.contains(':')) ||
      // Akhiran khusus jaringan lokal (tidak bisa didaftarkan di internet).
      ['.lan', '.local', '.home.arpa', '.internal'].any(host.endsWith)) {
    return true;
  }
  final b = host.split('.').map(int.tryParse).toList();
  if (b.length != 4 || b.any((x) => x == null || x < 0 || x > 255)) return false;
  final (p, q) = (b[0]!, b[1]!);
  return p == 127 ||
      p == 10 ||
      (p == 192 && q == 168) ||
      (p == 172 && q >= 16 && q <= 31);
}

class ApiClient {
  ApiClient({
    http.Client? client,
    this.alamat = alamatServer,
    this.token,
    this.saatBelumMasuk,
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String alamat;

  /// Token login; dikirim sebagai `Authorization: Bearer ...`.
  final String? token;

  /// Dipanggil saat server menolak token (sesi berakhir / dicabut).
  final void Function()? saatBelumMasuk;

  static const _batasWaktu = Duration(seconds: 15);

  Future<dynamic> get(String path) => _kirim('GET', path);
  Future<dynamic> post(String path, Object body) => _kirim('POST', path, body);
  Future<dynamic> put(String path, Object body) => _kirim('PUT', path, body);
  Future<dynamic> delete(String path) => _kirim('DELETE', path);

  /// GET yang hasilnya berkas (mis. PDF), bukan JSON.
  Future<List<int>> getBerkas(String path) async =>
      (await _kirimMentah('GET', path)).bodyBytes;

  Future<dynamic> _kirim(String metode, String path, [Object? body]) async {
    final response = await _kirimMentah(metode, path, body);
    final teks = utf8.decode(response.bodyBytes);
    return teks.isEmpty ? null : jsonDecode(teks);
  }

  Future<http.Response> _kirimMentah(
    String metode,
    String path, [
    Object? body,
  ]) async {
    if (!alamatAman(alamat)) {
      throw ApiException(
        'ALAMAT_TIDAK_AMAN',
        'Alamat server di internet harus memakai https://',
      );
    }
    final request = http.Request(metode, Uri.parse('$alamat/api$path'));
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final t = token;
    if (t != null) request.headers['authorization'] = 'Bearer $t';

    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(_batasWaktu),
      ).timeout(_batasWaktu);
    } on Exception {
      throw ApiException(
        'TIDAK_TERHUBUNG',
        'Tidak bisa terhubung ke server. Periksa koneksi internet kamu.',
      );
    }

    if (response.statusCode >= 400) {
      Object? data;
      try {
        data = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        data = null;
      }
      final kode = data is Map<String, dynamic> && data['kode'] is String
          ? data['kode'] as String
          : 'GALAT';
      if (kode == 'BELUM_MASUK') saatBelumMasuk?.call();
      if (data is Map<String, dynamic> && data['pesan'] is String) {
        throw ApiException(kode, data['pesan'] as String);
      }
      throw ApiException(
        'GALAT',
        'Server membalas dengan error ${response.statusCode}',
      );
    }
    return response;
  }
}
