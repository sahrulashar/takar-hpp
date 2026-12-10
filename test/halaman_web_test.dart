import 'package:flutter_test/flutter_test.dart';
import 'package:takar/core/halaman_web.dart';

void main() {
  test('alamat halaman legal mengikuti alamat server', () {
    expect(
      HalamanWeb.privasi.alamat('https://takar.contoh.id').toString(),
      'https://takar.contoh.id/privasi',
    );
    expect(
      HalamanWeb.syarat.alamat('http://127.0.0.1:8080').toString(),
      'http://127.0.0.1:8080/syarat',
    );
    expect(HalamanWeb.hapusAkun.jalur, '/hapus-akun');
  });
}
