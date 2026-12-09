import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'model.dart';

/// Semua panggilan ke server Takar, dengan hasil bertipe.
class TakarRepo {
  TakarRepo(this._api);

  final ApiClient _api;

  Future<Referensi> referensi() async =>
      Referensi.fromJson(await _api.get('/referensi') as Map<String, dynamic>);

  Future<Pengaturan> pengaturan() async => Pengaturan.fromJson(
    await _api.get('/pengaturan') as Map<String, dynamic>,
  );

  Future<Pengaturan> simpanPengaturan(Pengaturan p) async =>
      Pengaturan.fromJson(
        await _api.put('/pengaturan', p.toJson()) as Map<String, dynamic>,
      );

  Future<List<Bahan>> daftarBahan() async => [
    for (final b in await _api.get('/bahan') as List<dynamic>)
      Bahan.fromJson(b as Map<String, dynamic>),
  ];

  Future<Bahan> simpanBahan(int? id, InputBahan input) async {
    final json = id == null
        ? await _api.post('/bahan', input.toJson())
        : await _api.put('/bahan/$id', input.toJson());
    return Bahan.fromJson(json as Map<String, dynamic>);
  }

  Future<void> hapusBahan(int id) => _api.delete('/bahan/$id');

  Future<List<RingkasanResep>> daftarResep() async => [
    for (final r in await _api.get('/resep') as List<dynamic>)
      RingkasanResep.fromJson(r as Map<String, dynamic>),
  ];

  Future<Resep> resep(int id) async =>
      Resep.fromJson(await _api.get('/resep/$id') as Map<String, dynamic>);

  Future<Resep> simpanResep(int? id, InputResep input) async {
    final json = id == null
        ? await _api.post('/resep', input.toJson())
        : await _api.put('/resep/$id', input.toJson());
    return Resep.fromJson(json as Map<String, dynamic>);
  }

  Future<void> hapusResep(int id) => _api.delete('/resep/$id');

  Future<RincianHpp> hppResep(int id) async => RincianHpp.fromJson(
    await _api.get('/resep/$id/hpp') as Map<String, dynamic>,
  );

  /// HPP resep yang sedang diedit, tanpa menyimpan.
  Future<RincianHpp> hppDraf(int? resepId, InputResep input) async =>
      RincianHpp.fromJson(
        await _api.post('/hitung/hpp-draf', {
          'resep_id': resepId,
          'resep': input.toJson(),
        }) as Map<String, dynamic>,
      );
}

final repoProvider = Provider<TakarRepo>((ref) => TakarRepo(ApiClient()));

final referensiProvider = FutureProvider<Referensi>(
  (ref) => ref.watch(repoProvider).referensi(),
);

final pengaturanProvider = FutureProvider<Pengaturan>(
  (ref) => ref.watch(repoProvider).pengaturan(),
);

final daftarBahanProvider = FutureProvider<List<Bahan>>(
  (ref) => ref.watch(repoProvider).daftarBahan(),
);

final daftarResepProvider = FutureProvider<List<RingkasanResep>>(
  (ref) => ref.watch(repoProvider).daftarResep(),
);

final resepProvider = FutureProvider.family<Resep, int>(
  (ref, id) => ref.watch(repoProvider).resep(id),
);

final hppResepProvider = FutureProvider.family<RincianHpp, int>(
  (ref, id) => ref.watch(repoProvider).hppResep(id),
);

/// Dipanggil setelah bahan/resep berubah: harga bahan memengaruhi HPP semua resep.
void segarkanData(WidgetRef ref) {
  ref.invalidate(daftarBahanProvider);
  ref.invalidate(daftarResepProvider);
  ref.invalidate(resepProvider);
  ref.invalidate(hppResepProvider);
}
