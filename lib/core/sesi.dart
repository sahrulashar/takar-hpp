import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Tempat token login disimpan. Di HP: penyimpanan aman (Android Keystore),
/// bukan SharedPreferences biasa. Di test diganti versi memori.
abstract class PenyimpanToken {
  Future<String?> baca();
  Future<void> simpan(String token);
  Future<void> hapus();
}

class PenyimpanTokenAman implements PenyimpanToken {
  const PenyimpanTokenAman();

  static const _kunci = 'token_sesi';
  static const _simpanan = FlutterSecureStorage();

  @override
  Future<String?> baca() async {
    try {
      return await _simpanan.read(key: _kunci);
    } on Exception {
      // Data penyimpanan rusak (mis. setelah restore HP): anggap belum masuk.
      return null;
    }
  }

  @override
  Future<void> simpan(String token) => _simpanan.write(key: _kunci, value: token);

  @override
  Future<void> hapus() => _simpanan.delete(key: _kunci);
}

final penyimpanTokenProvider = Provider<PenyimpanToken>(
  (ref) => const PenyimpanTokenAman(),
);

/// Token yang terbaca saat aplikasi dibuka (lihat `main`).
final tokenAwalProvider = Provider<String?>((ref) => null);

/// Token login yang sedang dipakai. `null` = belum masuk.
final sesiProvider = NotifierProvider<SesiLogin, String?>(SesiLogin.new);

class SesiLogin extends Notifier<String?> {
  @override
  String? build() => ref.watch(tokenAwalProvider);

  Future<void> masuk(String token) async {
    await ref.read(penyimpanTokenProvider).simpan(token);
    state = token;
  }

  /// Hapus token dari HP (server sudah diberi tahu, atau sesinya sudah mati).
  Future<void> lupakan() async {
    if (state == null) return;
    state = null;
    await ref.read(penyimpanTokenProvider).hapus();
  }
}
