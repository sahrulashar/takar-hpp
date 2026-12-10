import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform, SocketException;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_client.dart';

/// Versi aplikasi yang ikut dikirim di laporan galat. Harus sama dengan `version`
/// di pubspec.yaml (dijaga oleh test).
const versiApp = '1.0.0+1';

/// Potong teks ke `maks` karakter Unicode (sama seperti hitungan server).
String potongTeks(String teks, int maks) {
  final r = teks.runes;
  return r.length <= maks ? teks : String.fromCharCodes(r.take(maks));
}

/// Mengirim galat yang tidak tertangkap ke server (`POST /api/galat`) supaya
/// kelihatan di halaman admin. Tidak pernah melempar galat sendiri.
///
/// - Galat jaringan biasa (server mati, sinyal hilang) tidak dilaporkan.
/// - Galat yang sama hanya dikirim sekali, paling banyak [maksPerJalan] laporan
///   setiap kali aplikasi dibuka.
class PelaporGalat {
  PelaporGalat({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Alamat server & token saat ini (diisi oleh aplikasi saat berjalan).
  String Function() alamat = () => alamatServer;
  String? Function() token = () => null;

  /// Halaman yang sedang dibuka, mis. `/resep/3`.
  String Function() lokasi = () => '';

  static const maksPerJalan = 10;
  final _sudah = <String>{};

  /// Galat yang memang bukan crash: tidak perlu dilaporkan.
  static bool diabaikan(Object galat) =>
      galat is ApiException ||
      galat is SocketException ||
      galat is TimeoutException ||
      galat is http.ClientException;

  static String _platform() {
    try {
      return '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
    } on Object {
      return 'tidak diketahui';
    }
  }

  /// Isi laporan (terpisah supaya mudah dites).
  static Map<String, Object?> isiLaporan(
    Object galat,
    StackTrace? stack, {
    required String lokasi,
    required String platform,
  }) {
    final teks = galat.toString();
    return {
      'pesan': potongTeks('${galat.runtimeType}: $teks', 500),
      'rincian': stack == null ? null : potongTeks(stack.toString(), 8000),
      'lokasi': lokasi.isEmpty ? null : lokasi,
      'versi_app': versiApp,
      'platform': potongTeks(platform, 40),
    };
  }

  /// Kirim laporan. Mengembalikan `true` jika benar-benar dikirim.
  Future<bool> lapor(Object galat, StackTrace? stack) async {
    try {
      if (diabaikan(galat)) return false;
      if (_sudah.length >= maksPerJalan) return false;
      final baris1 = stack?.toString().split('\n').first ?? '';
      if (!_sudah.add('${galat.runtimeType}|$galat|$baris1')) return false;

      final alamatSekarang = alamat();
      if (!alamatAman(alamatSekarang)) return false;
      final t = token();
      await _client
          .post(
            Uri.parse('$alamatSekarang/api/galat'),
            headers: {
              'content-type': 'application/json',
              if (t != null) 'authorization': 'Bearer $t',
            },
            body: jsonEncode(
              isiLaporan(galat, stack, lokasi: lokasi(), platform: _platform()),
            ),
          )
          .timeout(const Duration(seconds: 10));
      return true;
    } on Object catch (e) {
      debugPrint('laporan galat gagal dikirim: $e');
      return false;
    }
  }

  /// Pasang penangkap galat global Flutter & Dart.
  void pasang() {
    final bawaan = FlutterError.onError;
    FlutterError.onError = (detail) {
      bawaan?.call(detail);
      unawaited(lapor(detail.exception, detail.stack));
    };
    PlatformDispatcher.instance.onError = (galat, stack) {
      debugPrint('galat tak tertangkap: $galat');
      unawaited(lapor(galat, stack));
      return true;
    };
  }
}

/// Satu pelapor untuk seluruh aplikasi.
final pelaporGalat = PelaporGalat();
