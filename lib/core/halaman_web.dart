import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'alamat_server.dart';
import 'widgets.dart';

/// Halaman web publik di server Takar (lihat `server/web/`).
enum HalamanWeb {
  privasi('/privasi', 'Kebijakan Privasi'),
  syarat('/syarat', 'Syarat Layanan'),
  hapusAkun('/hapus-akun', 'Hapus akun');

  const HalamanWeb(this.jalur, this.judul);

  final String jalur;
  final String judul;

  /// Alamat lengkap di server yang sedang dipakai aplikasi.
  Uri alamat(String server) => Uri.parse('$server$jalur');
}

/// Buka halaman web di browser HP. Jika gagal, alamatnya ditampilkan supaya bisa dibuka manual.
Future<void> bukaHalamanWeb(
  BuildContext context,
  WidgetRef ref,
  HalamanWeb halaman,
) async {
  final alamat = halaman.alamat(ref.read(alamatServerProvider));
  var berhasil = false;
  try {
    berhasil = await launchUrl(alamat, mode: LaunchMode.externalApplication);
  } on Exception {
    berhasil = false;
  }
  if (!berhasil && context.mounted) {
    tampilkanPesan(
      context,
      'Tidak bisa membuka browser. Buka manual: $alamat',
      galat: true,
    );
  }
}
