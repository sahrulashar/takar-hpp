import 'dart:convert';

import 'package:http/http.dart' as http;

/// Alamat server Takar.
///
/// Default `http://127.0.0.1:8080` dipakai saat pengembangan: HP tersambung USB
/// dan port diteruskan ke PC dengan `adb reverse tcp:8080 tcp:8080`.
/// Ganti saat build: `flutter run --dart-define=API_URL=https://api.contoh.id`.
const String alamatServer = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://127.0.0.1:8080',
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

class ApiClient {
  ApiClient({http.Client? client, this.alamat = alamatServer})
    : _client = client ?? http.Client();

  final http.Client _client;
  final String alamat;

  static const _batasWaktu = Duration(seconds: 15);

  Future<dynamic> get(String path) => _kirim('GET', path);
  Future<dynamic> post(String path, Object body) => _kirim('POST', path, body);
  Future<dynamic> put(String path, Object body) => _kirim('PUT', path, body);
  Future<dynamic> delete(String path) => _kirim('DELETE', path);

  Future<dynamic> _kirim(String metode, String path, [Object? body]) async {
    final request = http.Request(metode, Uri.parse('$alamat/api$path'));
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }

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

    final teks = utf8.decode(response.bodyBytes);
    final data = teks.isEmpty ? null : jsonDecode(teks);
    if (response.statusCode >= 400) {
      if (data is Map<String, dynamic> && data['pesan'] is String) {
        throw ApiException(
          data['kode'] as String? ?? 'GALAT',
          data['pesan'] as String,
        );
      }
      throw ApiException(
        'GALAT',
        'Server membalas dengan error ${response.statusCode}',
      );
    }
    return data;
  }
}
