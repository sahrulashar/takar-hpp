import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takar/app/router.dart';
import 'package:takar/core/alamat_server.dart';
import 'package:takar/core/api_client.dart';
import 'package:takar/core/desain.dart';
import 'package:takar/core/model.dart';
import 'package:takar/core/sesi.dart';
import 'package:takar/core/takar_repo.dart';
import 'package:takar/features/akun/langganan.dart';
import 'package:takar/features/akun/pro_page.dart';
import 'package:takar/features/resep/resep_editor_page.dart';

import 'fase5_test.dart' show pengaturan;

Map<String, Object?> akunJson({bool pro = false, int jumlahResep = 2}) => {
  'email': 'ani@takar.id',
  'nama_usaha': 'Kue Bu Ani',
  'pro': pro,
  'pro_sampai': pro ? '2027-01-10T08:00:00Z' : null,
  'jumlah_resep': jumlahResep,
  'batas_resep': pro ? null : 5,
  'hari_riwayat': pro ? null : 30,
  'id_tagihan': '0123456789abcdef0123456789abcdef',
};

/// Penyimpan token di memori (pengganti Android Keystore).
class TokenMemori implements PenyimpanToken {
  String? isi;

  @override
  Future<String?> baca() async => isi;

  @override
  Future<void> simpan(String token) async => isi = token;

  @override
  Future<void> hapus() async => isi = null;
}

/// Server tiruan: (metode path) → (status, body). Mencatat semua permintaan.
class Server {
  Server(this.balasan);

  final Map<String, (int, Object?)> balasan;
  final List<http.Request> masuk = [];

  http.Client get klien => MockClient((req) async {
    masuk.add(req);
    final kunci = '${req.method} ${req.url.path.replaceFirst('/api', '')}';
    final (status, body) =
        balasan[kunci] ??
        (404, {'kode': 'TIDAK_DITEMUKAN', 'pesan': 'Tidak ada'});
    if (body is List<int>) return http.Response.bytes(body, status);
    return http.Response.bytes(utf8.encode(jsonEncode(body)), status);
  });

  /// Override repo yang tetap memakai token & penanganan 401 asli.
  Override get repo => repoProvider.overrideWith(
    (ref) => TakarRepo(
      ApiClient(
        client: klien,
        alamat: 'http://uji',
        token: ref.watch(sesiProvider),
        saatBelumMasuk: () => ref.read(sesiProvider.notifier).lupakan(),
      ),
    ),
  );
}

const _belumMasuk = (
  401,
  {
    'kode': 'BELUM_MASUK',
    'pesan': 'Sesi kamu sudah berakhir. Silakan masuk lagi.',
  },
);

Widget aplikasi(
  Server server,
  TokenMemori token, {
  List<Override> lain = const [],
}) => ProviderScope(
  retry: (_, _) => null,
  overrides: [
    server.repo,
    penyimpanTokenProvider.overrideWithValue(token),
    tokenAwalProvider.overrideWithValue(token.isi),
    ...lain,
  ],
  child: Consumer(
    builder: (_, ref, _) =>
        MaterialApp.router(routerConfig: ref.watch(routerProvider)),
  ),
);

Future<void> tunggu(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class TokoTiruan implements TokoLangganan {
  final aliran = StreamController<List<PembelianMasuk>>.broadcast();
  final selesai = <String>[];
  final dipulihkan = <String>[];

  @override
  Stream<List<PembelianMasuk>> get pembelian => aliran.stream;

  @override
  Future<ProdukPro?> cariProduk(String id) async =>
      const ProdukPro(id: idProdukPro, harga: 'Rp29.000');

  @override
  Future<void> beli(ProdukPro produk, String idTagihan) async {}

  @override
  Future<void> pulihkan(String idTagihan) async => dipulihkan.add(idTagihan);

  @override
  Future<void> selesaikan(PembelianMasuk p) async => selesai.add(p.token);
}

void main() {
  setUpAll(() {
    pakaiGoogleFonts = false;
    latarBergerak = false;
    return initializeDateFormatting('id_ID');
  });

  test('http hanya untuk jaringan sendiri, internet wajib https', () {
    for (final aman in [
      'http://127.0.0.1:8080',
      'http://localhost:8080',
      'http://192.168.1.5:8080',
      'http://10.0.2.2:8080',
      'http://172.20.0.3',
      'http://pc.lan:8080',
      'http://uji',
      'https://api.takar.id',
    ]) {
      expect(alamatAman(aman), isTrue, reason: aman);
    }
    for (final bahaya in [
      'http://api.takar.id',
      'http://8.8.8.8',
      'http://172.32.0.1',
      'http://192.169.1.1',
      'ftp://192.168.1.5',
      'bukan alamat',
    ]) {
      expect(alamatAman(bahaya), isFalse, reason: bahaya);
    }
    expect(rapikanAlamat('api.takar.id'), isNull);
    expect(rapikanAlamat('https://api.takar.id/'), 'https://api.takar.id');
  });

  test('token dikirim sebagai Bearer, 401 memanggil saatBelumMasuk', () async {
    final server = Server({
      'GET /bahan': (200, <Object>[]),
      'GET /akun': _belumMasuk,
      'POST /akun/masuk': (
        401,
        {'kode': 'MASUK_GAGAL', 'pesan': 'Email atau kata sandi salah'},
      ),
    });
    var keluar = 0;
    final api = ApiClient(
      client: server.klien,
      alamat: 'http://uji',
      token: 'tok-123',
      saatBelumMasuk: () => keluar++,
    );
    await api.get('/bahan');
    expect(server.masuk.single.headers['authorization'], 'Bearer tok-123');

    await expectLater(api.get('/akun'), throwsA(isA<ApiException>()));
    expect(keluar, 1);
    // Sandi salah BUKAN tanda sesi mati
    await expectLater(
      api.post('/akun/masuk', {'email': 'a@b.c', 'sandi': 'x'}),
      throwsA(isA<ApiException>()),
    );
    expect(keluar, 1);

    // Alamat internet tanpa https ditolak sebelum mengirim apa pun
    final bocor = ApiClient(
      client: server.klien,
      alamat: 'http://api.takar.id',
      token: 't',
    );
    final jumlah = server.masuk.length;
    await expectLater(
      bocor.get('/bahan'),
      throwsA(
        isA<ApiException>().having((e) => e.kode, 'kode', 'ALAMAT_TIDAK_AMAN'),
      ),
    );
    expect(server.masuk.length, jumlah);
  });

  test('model akun & batas resep', () {
    final gratis = Akun.fromJson(akunJson(jumlahResep: 4));
    expect(gratis.bisaTambahResep, isTrue);
    expect(Akun.fromJson(akunJson(jumlahResep: 5)).bisaTambahResep, isFalse);
    final pro = Akun.fromJson(akunJson(pro: true, jumlahResep: 50));
    expect(pro.bisaTambahResep, isTrue);
    expect(pro.proSampai, DateTime.utc(2027, 1, 10, 8));
  });

  testWidgets('belum masuk → halaman masuk; berhasil masuk → token disimpan', (
    tester,
  ) async {
    final server = Server({
      'POST /akun/masuk': (200, {'token': 'tok-baru', 'akun': akunJson()}),
      'GET /pengaturan': (200, pengaturan()),
    });
    final token = TokenMemori();
    await tester.pumpWidget(aplikasi(server, token));
    await tunggu(tester);
    expect(find.text('Masuk ke akunmu'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'nama@contoh.com'),
      'ani@takar.id',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kata sandimu'),
      'rahasia123',
    );
    await tester.ensureVisible(find.text('Masuk'));
    await tester.pump();
    await tester.tap(find.text('Masuk'));
    await tunggu(tester);

    expect(token.isi, 'tok-baru');
    expect(find.text('Masuk ke akunmu'), findsNothing);
    final body = jsonDecode(server.masuk.first.body) as Map<String, dynamic>;
    expect(body, {'email': 'ani@takar.id', 'sandi': 'rahasia123'});
    // Permintaan berikutnya membawa token
    expect(server.masuk.last.headers['authorization'], 'Bearer tok-baru');
  });

  testWidgets('mode daftar: isian nama usaha & data terkirim ke /akun/daftar', (
    tester,
  ) async {
    final server = Server({
      'POST /akun/daftar': (201, {'token': 'tok-daftar', 'akun': akunJson()}),
      'GET /pengaturan': (200, pengaturan()),
    });
    final token = TokenMemori();
    await tester.pumpWidget(aplikasi(server, token));
    await tunggu(tester);
    await tester.ensureVisible(find.text('Belum punya akun? Daftar gratis'));
    await tester.pump();
    await tester.tap(find.text('Belum punya akun? Daftar gratis'));
    await tunggu(tester);
    expect(find.text('Buat akun baru'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'nama@contoh.com'),
      'budi@takar.id',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Minimal 8 karakter'),
      'pendek',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'mis. Kue Bu Ani'),
      'Warung Budi',
    );
    await tester.ensureVisible(find.text('Buat akun'));
    await tester.tap(find.text('Buat akun'));
    await tunggu(tester);
    // Sandi terlalu pendek: ditolak di HP, tidak ada yang dikirim
    expect(find.text('Minimal 8 karakter'), findsWidgets);
    expect(server.masuk, isEmpty);

    await tester.enterText(find.byType(TextFormField).at(1), 'rahasia123');
    await tester.ensureVisible(find.text('Buat akun'));
    await tester.tap(find.text('Buat akun'));
    await tunggu(tester);
    expect(jsonDecode(server.masuk.first.body), {
      'email': 'budi@takar.id',
      'sandi': 'rahasia123',
      'nama_usaha': 'Warung Budi',
    });
    expect(token.isi, 'tok-daftar');
  });

  testWidgets('sandi salah: pesan tampil, tetap di halaman masuk', (
    tester,
  ) async {
    final server = Server({
      'POST /akun/masuk': (
        401,
        {'kode': 'MASUK_GAGAL', 'pesan': 'Email atau kata sandi salah'},
      ),
    });
    final token = TokenMemori();
    await tester.pumpWidget(aplikasi(server, token));
    await tunggu(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'nama@contoh.com'),
      'ani@takar.id',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kata sandimu'),
      'salah',
    );
    await tester.ensureVisible(find.text('Masuk'));
    await tester.pump();
    await tester.tap(find.text('Masuk'));
    await tunggu(tester);
    expect(find.text('Email atau kata sandi salah'), findsOneWidget);
    expect(find.text('Masuk ke akunmu'), findsOneWidget);
    expect(token.isi, isNull);
  });

  testWidgets(
    'sesi dicabut server → token dihapus & kembali ke halaman masuk',
    (tester) async {
      final server = Server({'GET /pengaturan': _belumMasuk});
      final token = TokenMemori()..isi = 'tok-lama';
      await tester.pumpWidget(aplikasi(server, token));
      await tunggu(tester);
      expect(server.masuk.first.headers['authorization'], 'Bearer tok-lama');
      expect(token.isi, isNull);
      expect(find.text('Masuk ke akunmu'), findsOneWidget);
    },
  );

  testWidgets('resep ke-6 di paket gratis: editor diganti ajakan Pro', (
    tester,
  ) async {
    final server = Server({'GET /akun': (200, akunJson(jumlahResep: 5))});
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [server.repo, tokenAwalProvider.overrideWithValue('t')],
        child: const MaterialApp(home: ResepEditorPage()),
      ),
    );
    await tunggu(tester);
    expect(find.text('Sudah 5 resep'), findsOneWidget);
    expect(find.text('Lihat Takar Pro'), findsOneWidget);
  });

  group('ekspor PDF', () {
    Widget tombol(Server server, List<(Uint8List, String)> dibagikan) =>
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            server.repo,
            tokenAwalProvider.overrideWithValue('t'),
            bagikanPdfProvider.overrideWithValue(
              (isi, nama) async => dibagikan.add((isi, nama)),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  ref.watch(akunProvider);
                  return TextButton(
                    onPressed: () =>
                        eksporPdf(context, ref, 7, 'Nastar Keju (500g)'),
                    child: const Text('PDF'),
                  );
                },
              ),
            ),
          ),
        );

    testWidgets('akun gratis → ditawari Pro, PDF tidak diminta', (
      tester,
    ) async {
      final server = Server({'GET /akun': (200, akunJson())});
      final dibagikan = <(Uint8List, String)>[];
      await tester.pumpWidget(tombol(server, dibagikan));
      await tunggu(tester);
      await tester.tap(find.text('PDF'));
      await tunggu(tester);
      expect(find.text('Fitur Takar Pro'), findsOneWidget);
      expect(server.masuk.where((r) => r.url.path.endsWith('/pdf')), isEmpty);
      expect(dibagikan, isEmpty);
    });

    testWidgets('akun Pro → PDF diunduh & dibagikan', (tester) async {
      final isi = utf8.encode('%PDF-1.4 isi');
      final server = Server({
        'GET /akun': (200, akunJson(pro: true)),
        'GET /resep/7/pdf': (200, isi),
      });
      final dibagikan = <(Uint8List, String)>[];
      await tester.pumpWidget(tombol(server, dibagikan));
      await tunggu(tester);
      await tester.tap(find.text('PDF'));
      await tunggu(tester);
      expect(dibagikan.single.$2, 'takar-nastar-keju-500g.pdf');
      expect(dibagikan.single.$1, isi);
    });
  });

  test(
    'pembelian Google Play diverifikasi server dulu, baru diselesaikan',
    () async {
      final server = Server({
        'POST /langganan/google': (200, akunJson(pro: true)),
      });
      final toko = TokoTiruan();
      final c = ProviderContainer(
        overrides: [
          server.repo,
          tokenAwalProvider.overrideWithValue('t'),
          tokoLanggananProvider.overrideWithValue(toko),
        ],
      );
      addTearDown(c.dispose);
      c.listen(pengelolaLanggananProvider, (_, _) {});

      toko.aliran.add([
        const PembelianMasuk(
          produkId: idProdukPro,
          token: 'token-sah',
          status: StatusBeli.berhasil,
          perluDiselesaikan: true,
        ),
      ]);
      await pumpEventQueue();
      final kirim = server.masuk.single;
      expect(kirim.url.path, '/api/langganan/google');
      expect(jsonDecode(kirim.body), {
        'produk_id': idProdukPro,
        'token_pembelian': 'token-sah',
      });
      expect(toko.selesai, ['token-sah']);
      expect(c.read(pengelolaLanggananProvider).galat, isFalse);

      // Ditolak server (mis. milik akun lain) → TIDAK diselesaikan/acknowledge
      server.balasan['POST /langganan/google'] = (
        422,
        {
          'kode': 'PEMBELIAN_TIDAK_SAH',
          'pesan': 'Pembelian ini bukan milik akun yang sedang masuk',
        },
      );
      toko.aliran.add([
        const PembelianMasuk(
          produkId: idProdukPro,
          token: 'token-orang',
          status: StatusBeli.berhasil,
          perluDiselesaikan: true,
        ),
      ]);
      await pumpEventQueue();
      expect(toko.selesai, ['token-sah']);
      final k = c.read(pengelolaLanggananProvider);
      expect(k.galat, isTrue);
      expect(k.pesan, contains('bukan milik'));

      // Produk lain diabaikan
      final sebelum = server.masuk.length;
      toko.aliran.add([
        const PembelianMasuk(
          produkId: 'lain',
          token: 'x',
          status: StatusBeli.berhasil,
        ),
      ]);
      await pumpEventQueue();
      expect(server.masuk.length, sebelum);
    },
  );

  test(
    'pulihkan diam-diam: sekali per akun, penolakan server tidak jadi galat',
    () async {
      final server = Server({
        'POST /langganan/google': (
          422,
          {
            'kode': 'PEMBELIAN_TIDAK_SAH',
            'pesan': 'Pembelian ini bukan milik akun yang sedang masuk',
          },
        ),
      });
      final toko = TokoTiruan();
      final c = ProviderContainer(
        overrides: [
          server.repo,
          tokenAwalProvider.overrideWithValue('t'),
          tokoLanggananProvider.overrideWithValue(toko),
        ],
      );
      addTearDown(c.dispose);
      c.listen(pengelolaLanggananProvider, (_, _) {});
      final pengelola = c.read(pengelolaLanggananProvider.notifier);

      await pengelola.pulihkanDiam('tagihan-1');
      await pengelola.pulihkanDiam('tagihan-1');
      expect(toko.dipulihkan, ['tagihan-1']);

      // Langganan milik akun Takar lain di akun Google yang sama: diam saja.
      toko.aliran.add([
        const PembelianMasuk(
          produkId: idProdukPro,
          token: 'token-orang',
          status: StatusBeli.berhasil,
          perluDiselesaikan: true,
        ),
      ]);
      await pumpEventQueue();
      expect(server.masuk.single.url.path, '/api/langganan/google');
      expect(c.read(pengelolaLanggananProvider).galat, isFalse);
      expect(toko.selesai, isEmpty);
    },
  );
}
