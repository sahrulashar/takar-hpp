import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

const _kunci = 'alamat_server';

/// Alamat yang tersimpan di HP (dibaca sekali saat aplikasi dibuka, lihat `main`).
final alamatAwalProvider = Provider<String>((ref) => alamatServer);

/// Alamat server Takar yang sedang dipakai. Bisa diganti di Pengaturan,
/// mis. `http://192.168.1.5:8080` saat server berjalan di PC lewat Wi-Fi.
final alamatServerProvider = NotifierProvider<AlamatServer, String>(
  AlamatServer.new,
);

class AlamatServer extends Notifier<String> {
  @override
  String build() => ref.watch(alamatAwalProvider);

  /// Simpan alamat baru. `null` atau kosong = kembali ke alamat bawaan.
  Future<void> ganti(String? alamat) async {
    final rapi = rapikanAlamat(alamat ?? '') ?? alamatServer;
    final prefs = await SharedPreferences.getInstance();
    if (rapi == alamatServer) {
      await prefs.remove(_kunci);
    } else {
      await prefs.setString(_kunci, rapi);
    }
    state = rapi;
  }
}

/// Baca alamat tersimpan; dipanggil di `main` sebelum aplikasi tampil.
Future<String> bacaAlamatTersimpan() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString(_kunci) ?? alamatServer;
}

/// "192.168.1.5:8080" → "http://192.168.1.5:8080". `null` jika tidak valid,
/// atau jika alamat internet tanpa https (lihat [alamatAman]).
String? rapikanAlamat(String teks) {
  var t = teks.trim();
  if (t.isEmpty) return null;
  if (!t.contains('://')) t = 'http://$t';
  while (t.endsWith('/')) {
    t = t.substring(0, t.length - 1);
  }
  final uri = Uri.tryParse(t);
  if (uri == null ||
      !(uri.scheme == 'http' || uri.scheme == 'https') ||
      uri.host.isEmpty ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      uri.hasQuery ||
      !alamatAman(t)) {
    return null;
  }
  return t;
}
