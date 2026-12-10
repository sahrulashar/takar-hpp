import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'alamat_server.dart';
import 'api_client.dart';
import 'model.dart';
import 'sesi.dart';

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
  /// Biaya per gram/ml/butir untuk isian form bahan, tanpa menyimpan.
  Future<BiayaBahan> biayaBahan(InputBahan input) async => BiayaBahan.fromJson(
    await _api.post('/hitung/biaya-bahan', input.toJson())
        as Map<String, dynamic>,
  );

  Future<RincianHpp> hppDraf(int? resepId, InputResep input) async =>
      RincianHpp.fromJson(
        await _api.post('/hitung/hpp-draf', {
          'resep_id': resepId,
          'resep': input.toJson(),
        }) as Map<String, dynamic>,
      );

  /// Analisis harga jual & harga saran per channel. [hargaJual] = pratinjau, tidak disimpan.
  Future<HargaResep> hargaResep(int id, {int? hargaJual}) async =>
      HargaResep.fromJson(
        await _api.get(
          hargaJual == null
              ? '/resep/$id/harga'
              : '/resep/$id/harga?harga_jual=$hargaJual',
        ) as Map<String, dynamic>,
      );

  Future<HargaResep> simpanHargaJual(int id, int? hargaJual) async =>
      HargaResep.fromJson(
        await _api.put('/resep/$id/harga-jual', {'harga_jual': hargaJual})
            as Map<String, dynamic>,
      );

  /// Hitung balik modal. Parameter kosong = pakai nilai tersimpan (pengaturan / resep).
  Future<Bep> bep(int resepId, {int? biayaTetap, int? hariBuka}) async {
    final q = <String, String>{
      'biaya_tetap': ?biayaTetap?.toString(),
      'hari_buka': ?hariBuka?.toString(),
    };
    final query = q.isEmpty ? '' : '?${Uri(queryParameters: q).query}';
    return Bep.fromJson(
      await _api.get('/resep/$resepId/bep$query') as Map<String, dynamic>,
    );
  }

  /// Simulasi harga bahan naik/turun [persen]%. Tidak menyimpan apa pun.
  Future<Simulasi> simulasi(int bahanId, double persen) async =>
      Simulasi.fromJson(
        await _api.get('/simulasi?bahan_id=$bahanId&persen=$persen')
            as Map<String, dynamic>,
      );

  Future<Dashboard> dashboard() async =>
      Dashboard.fromJson(await _api.get('/dashboard') as Map<String, dynamic>);

  /// Simpan banyak harga bahan sekaligus. [perubahan]: id bahan → harga beli baru.
  /// Dengan [pratinjau], server hanya menghitung dampaknya (tidak menyimpan).
  Future<HasilHargaMassal> updateHargaMassal(
    Map<int, int> perubahan, {
    bool pratinjau = false,
  }) async => HasilHargaMassal.fromJson(
        await _api.post('/bahan/harga-massal', {
          if (pratinjau) 'pratinjau': true,
          'perubahan': [
            for (final e in perubahan.entries)
              {'bahan_id': e.key, 'harga_beli': e.value},
          ],
        }) as Map<String, dynamic>,
      );

  Future<List<Channel>> daftarChannel() async => [
    for (final c in await _api.get('/channel') as List<dynamic>)
      Channel.fromJson(c as Map<String, dynamic>),
  ];

  Future<void> simpanChannel(int? id, String nama, double komisiPersen) async {
    final data = {'nama': nama, 'komisi_persen': komisiPersen};
    if (id == null) {
      await _api.post('/channel', data);
    } else {
      await _api.put('/channel/$id', data);
    }
  }

  Future<void> hapusChannel(int id) => _api.delete('/channel/$id');

  /// Cek server bisa dihubungi.
  Future<void> kesehatan() => _api.get('/kesehatan');

  // ---- Akun & langganan ----

  Future<HasilMasuk> daftar(
    String email,
    String sandi,
    String namaUsaha,
  ) async => HasilMasuk.fromJson(
    await _api.post('/akun/daftar', {
      'email': email,
      'sandi': sandi,
      'nama_usaha': namaUsaha,
    }) as Map<String, dynamic>,
  );

  Future<HasilMasuk> masuk(String email, String sandi) async =>
      HasilMasuk.fromJson(
        await _api.post('/akun/masuk', {'email': email, 'sandi': sandi})
            as Map<String, dynamic>,
      );

  Future<void> keluar() => _api.post('/akun/keluar', const <String, Object>{});

  Future<Akun> akun() async =>
      Akun.fromJson(await _api.get('/akun') as Map<String, dynamic>);

  Future<void> gantiSandi(String lama, String baru) =>
      _api.put('/akun/sandi', {'sandi_lama': lama, 'sandi_baru': baru});

  Future<void> hapusAkun(String sandi) =>
      _api.post('/akun/hapus', {'sandi': sandi});

  /// Minta kode reset sandi ke email. Server selalu menjawab sama, terdaftar atau tidak.
  Future<void> lupaSandi(String email) =>
      _api.post('/akun/lupa-sandi', {'email': email});

  /// Ganti sandi dengan kode dari email, lalu langsung masuk.
  Future<HasilMasuk> resetSandi(
    String email,
    String kode,
    String sandiBaru,
  ) async => HasilMasuk.fromJson(
    await _api.post('/akun/reset-sandi', {
      'email': email,
      'kode': kode,
      'sandi_baru': sandiBaru,
    }) as Map<String, dynamic>,
  );

  /// Kirim (ulang) kode verifikasi ke email akun ini.
  Future<void> kirimKodeVerifikasi() =>
      _api.post('/akun/verifikasi/kirim', const <String, Object>{});

  /// Cocokkan kode verifikasi email.
  Future<Akun> verifikasiEmail(String kode) async => Akun.fromJson(
    await _api.post('/akun/verifikasi', {'kode': kode}) as Map<String, dynamic>,
  );

  // ---- Admin (hanya untuk akun admin; selain itu server menjawab 404) ----

  /// Status 2FA admin sesi ini: (sudah diaktifkan di server, sudah memasukkan kode).
  Future<({bool aktif, bool terverifikasi})> status2faAdmin() async {
    final j = await _api.get('/admin/2fa') as Map<String, dynamic>;
    return (
      aktif: j['aktif'] == true,
      terverifikasi: j['terverifikasi'] == true,
    );
  }

  /// Masukkan kode 6 angka dari aplikasi authenticator untuk membuka halaman admin.
  Future<void> verifikasi2faAdmin(String kode) =>
      _api.post('/admin/2fa', {'kode': kode});

  Future<RingkasanAdmin> ringkasanAdmin() async => RingkasanAdmin.fromJson(
    await _api.get('/admin/ringkasan') as Map<String, dynamic>,
  );

  Future<List<PenggunaAdmin>> penggunaAdmin({
    String cari = '',
    int halaman = 0,
  }) async => [
    for (final p in await _api.get(
      '/admin/pengguna?cari=${Uri.encodeQueryComponent(cari)}'
      '&halaman=$halaman',
    ) as List)
      PenggunaAdmin.fromJson(p as Map<String, dynamic>),
  ];

  /// Tambah Pro sekian hari; 0 = cabut.
  Future<PenggunaAdmin> aturProPengguna(int id, int hari) async =>
      PenggunaAdmin.fromJson(
        await _api.post('/admin/pengguna/$id/pro', {'hari': hari})
            as Map<String, dynamic>,
      );

  /// Keluarkan dari semua HP. Mengembalikan jumlah sesi yang dihapus.
  Future<int> keluarkanPengguna(int id) async =>
      ((await _api.post(
                '/admin/pengguna/$id/keluarkan',
                const <String, Object>{},
              ) as Map<String, dynamic>)['jumlah']
              as num)
          .toInt();

  Future<void> kirimResetPengguna(int id) =>
      _api.post('/admin/pengguna/$id/kirim-reset', const <String, Object>{});

  Future<List<LaporanGalat>> laporanGalat({String? sumber}) async => [
    for (final g in await _api.get(
      '/admin/galat${sumber == null ? '' : '?sumber=$sumber'}',
    ) as List)
      LaporanGalat.fromJson(g as Map<String, dynamic>),
  ];

  Future<int> bersihkanGalat() async =>
      ((await _api.delete('/admin/galat') as Map<String, dynamic>)['jumlah']
              as num)
          .toInt();

  Future<List<LogAdmin>> logAdmin() async => [
    for (final l in await _api.get('/admin/log') as List)
      LogAdmin.fromJson(l as Map<String, dynamic>),
  ];

  /// Kirim token pembelian Google Play ke server untuk diperiksa ke Google.
  Future<Akun> verifikasiLangganan(
    String produkId,
    String tokenPembelian,
  ) async => Akun.fromJson(
    await _api.post('/langganan/google', {
      'produk_id': produkId,
      'token_pembelian': tokenPembelian,
    }) as Map<String, dynamic>,
  );

  /// Kartu resep PDF (khusus Pro).
  Future<List<int>> pdfResep(int id) => _api.getBerkas('/resep/$id/pdf');

  /// Seluruh data usaha sebagai isi berkas cadangan (JSON).
  Future<Map<String, dynamic>> cadangan() async =>
      await _api.get('/cadangan') as Map<String, dynamic>;

  /// Ganti seluruh data dengan isi berkas cadangan.
  Future<HasilPulih> pulihkan(Map<String, dynamic> isi) async =>
      HasilPulih.fromJson(
        await _api.post('/cadangan', isi) as Map<String, dynamic>,
      );
}

final repoProvider = Provider<TakarRepo>(
  (ref) => TakarRepo(
    ApiClient(
      alamat: ref.watch(alamatServerProvider),
      token: ref.watch(sesiProvider),
      // Sesi ditolak server → hapus token; router lalu membuka halaman masuk.
      saatBelumMasuk: () => ref.read(sesiProvider.notifier).lupakan(),
    ),
  ),
);

/// Akun yang sedang masuk & status Pro-nya.
final akunProvider = FutureProvider<Akun>(
  (ref) => ref.watch(repoProvider).akun(),
);

/// SATU-SATUNYA titik cek Pro di aplikasi. Selama akun belum termuat: dianggap gratis.
/// (Batas sebenarnya tetap dijaga server; ini hanya untuk tampilan.)
final isProProvider = Provider<bool>(
  (ref) => ref.watch(akunProvider).value?.pro ?? false,
);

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

final hargaResepProvider = FutureProvider.family<HargaResep, int>(
  (ref, id) => ref.watch(repoProvider).hargaResep(id),
);

/// Kunci: (id resep, biaya tetap, hari buka).
final bepProvider = FutureProvider.autoDispose.family<Bep, (int, int, int)>(
  (ref, k) =>
      ref.watch(repoProvider).bep(k.$1, biayaTetap: k.$2, hariBuka: k.$3),
);

/// Balik modal satu resep memakai biaya tetap tersimpan & hari buka bawaan.
final bepResepProvider = FutureProvider.autoDispose.family<Bep, int>(
  (ref, id) => ref.watch(repoProvider).bep(id),
);

/// Kunci: (id bahan, persen perubahan).
final simulasiProvider = FutureProvider.autoDispose
    .family<Simulasi, (int, double)>(
      (ref, k) => ref.watch(repoProvider).simulasi(k.$1, k.$2),
    );

final dashboardProvider = FutureProvider<Dashboard>(
  (ref) => ref.watch(repoProvider).dashboard(),
);

final daftarChannelProvider = FutureProvider<List<Channel>>(
  (ref) => ref.watch(repoProvider).daftarChannel(),
);

/// Dipanggil setelah bahan/resep/pengaturan berubah: harga bahan, margin, dan komisi
/// memengaruhi HPP & status semua resep.
void segarkanData(WidgetRef ref) {
  ref.invalidate(akunProvider);
  ref.invalidate(daftarBahanProvider);
  ref.invalidate(daftarResepProvider);
  ref.invalidate(resepProvider);
  ref.invalidate(hppResepProvider);
  ref.invalidate(hargaResepProvider);
  ref.invalidate(dashboardProvider);
  ref.invalidate(bepProvider);
  ref.invalidate(bepResepProvider);
  ref.invalidate(simulasiProvider);
}
