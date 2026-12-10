import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takar/core/api_client.dart';
import 'package:takar/core/desain.dart';
import 'package:takar/core/pelapor_galat.dart';
import 'package:takar/core/sesi.dart';
import 'package:takar/features/admin/admin_page.dart';

import 'fase7_test.dart';
import 'lupa_sandi_test.dart' show bagianAkun, ketuk;

Map<String, Object?> penggunaJson({
  int id = 7,
  String email = 'budi@warung.id',
  bool pro = false,
}) => {
  'id': id,
  'email': email,
  'nama_usaha': 'Warung Budi',
  'dibuat_pada': '2026-12-01T03:00:00Z',
  'terakhir_masuk': '2026-12-09T03:00:00Z',
  'pro_sampai': pro ? '2027-01-08T03:00:00Z' : null,
  'pro': pro,
  'email_terverifikasi': false,
  'admin': false,
  'jumlah_resep': 4,
  'jumlah_bahan': 12,
};

Widget halamanAdmin(Server server) => ProviderScope(
  retry: (_, _) => null,
  overrides: [
    server.repo,
    penyimpanTokenProvider.overrideWithValue(TokenMemori()..isi = 'tok'),
    tokenAwalProvider.overrideWithValue('tok'),
  ],
  child: const MaterialApp(home: AdminPage()),
);

void main() {
  setUpAll(() {
    pakaiGoogleFonts = false;
    latarBergerak = false;
    return initializeDateFormatting('id_ID');
  });

  test('waktu relatif', () {
    final s = DateTime.utc(2026, 12, 10, 12);
    expect(
      waktuLalu(s.subtract(const Duration(seconds: 20)), sekarang: s),
      'baru saja',
    );
    expect(
      waktuLalu(s.subtract(const Duration(minutes: 5)), sekarang: s),
      '5 menit lalu',
    );
    expect(
      waktuLalu(s.subtract(const Duration(hours: 3)), sekarang: s),
      '3 jam lalu',
    );
    expect(
      waktuLalu(s.subtract(const Duration(days: 2)), sekarang: s),
      '2 hari lalu',
    );
    expect(waktuLalu(DateTime.utc(2026, 1, 5), sekarang: s), '5 Jan 2026');
    expect(labelAksi('BERI_PRO'), 'Beri Pro');
    expect(labelAksi('AKSI_BARU'), 'AKSI_BARU');
  });

  test('versi di laporan galat sama dengan pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final versi = RegExp(
      r'^version:\s*(\S+)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);
    expect(versiApp, versi);
  });

  group('pelapor galat', () {
    late List<http.Request> masuk;
    late PelaporGalat pelapor;

    setUp(() {
      masuk = [];
      pelapor =
          PelaporGalat(
              client: MockClient((req) async {
                masuk.add(req);
                return http.Response('', 204);
              }),
            )
            ..alamat = (() => 'http://uji')
            ..token = (() => 'tok-1')
            ..lokasi = (() => '/resep/3');
    });

    test('mengirim laporan ke /api/galat dengan token & isi lengkap', () async {
      final stack = StackTrace.current;
      expect(await pelapor.lapor(StateError('rusak'), stack), isTrue);
      final req = masuk.single;
      expect(req.url.toString(), 'http://uji/api/galat');
      expect(req.headers['authorization'], 'Bearer tok-1');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['pesan'], 'StateError: Bad state: rusak');
      expect(body['lokasi'], '/resep/3');
      expect(body['versi_app'], versiApp);
      expect(body['rincian'], contains('admin_test.dart'));
    });

    test(
      'galat jaringan diabaikan, galat sama dikirim sekali, maks 10',
      () async {
        expect(
          await pelapor.lapor(ApiException('X', 'server mati'), null),
          isFalse,
        );
        expect(
          await pelapor.lapor(const SocketException('putus'), null),
          isFalse,
        );
        expect(
          await pelapor.lapor(http.ClientException('putus'), null),
          isFalse,
        );
        expect(masuk, isEmpty);

        expect(await pelapor.lapor(StateError('a'), null), isTrue);
        expect(await pelapor.lapor(StateError('a'), null), isFalse);
        for (var i = 0; i < 20; i++) {
          await pelapor.lapor(StateError('galat $i'), null);
        }
        expect(masuk, hasLength(PelaporGalat.maksPerJalan));
      },
    );

    test('alamat internet tanpa https tidak dikirimi', () async {
      pelapor.alamat = () => 'http://api.takar.id';
      expect(await pelapor.lapor(StateError('a'), null), isFalse);
      expect(masuk, isEmpty);
    });

    test('server mati: pelapor tidak ikut melempar galat', () async {
      final rusak = PelaporGalat(
        client: MockClient((_) async => throw const SocketException('mati')),
      )..alamat = (() => 'http://uji');
      expect(await rusak.lapor(StateError('a'), null), isFalse);
    });

    test('teks dipotong per karakter Unicode', () {
      final isi = PelaporGalat.isiLaporan(
        StateError('✓' * 900),
        null,
        lokasi: '',
        platform: 'android ${'x' * 100}',
      );
      expect((isi['pesan']! as String).runes.length, 500);
      expect((isi['platform']! as String).length, 40);
      expect(isi['lokasi'], isNull);
      expect(isi['rincian'], isNull);
      expect(potongTeks('abc', 5), 'abc');
    });
  });

  testWidgets('menu Admin hanya untuk akun admin', (tester) async {
    final biasa = Server({'GET /akun': (200, akunJson())});
    await tester.pumpWidget(bagianAkun(biasa, TokenMemori()..isi = 'tok'));
    await tunggu(tester);
    expect(find.text('Admin'), findsNothing);

    final admin = Server({
      'GET /akun': (200, {...akunJson(), 'admin': true}),
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(bagianAkun(admin, TokenMemori()..isi = 'tok'));
    await tunggu(tester);
    expect(find.text('Admin'), findsOneWidget);
  });

  testWidgets('admin tanpa 2FA aktif: diberi petunjuk, data tidak dimuat', (
    tester,
  ) async {
    final server = Server({
      'GET /admin/2fa': (200, {'aktif': false, 'terverifikasi': false}),
    });
    await tester.pumpWidget(halamanAdmin(server));
    await tunggu(tester);
    expect(find.textContaining('takar_server admin-2fa'), findsOneWidget);
    expect(find.byKey(const Key('kode-2fa')), findsNothing);
    expect(server.masuk.map((r) => r.url.path), ['/api/admin/2fa']);
  });

  testWidgets('halaman admin: ringkasan, cari, beri Pro, galat, jejak', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final server = Server({
      'GET /admin/2fa': (200, {'aktif': true, 'terverifikasi': false}),
      'POST /admin/2fa': (200, {'aktif': true, 'terverifikasi': true}),
      'GET /admin/ringkasan': (
        200,
        {
          'jumlah_pengguna': 12,
          'baru_7_hari': 3,
          'pro_aktif': 2,
          'terverifikasi': 9,
          'galat_app_24_jam': 1,
          'galat_server_24_jam': 0,
        },
      ),
      'GET /admin/pengguna': (200, [penggunaJson()]),
      'POST /admin/pengguna/7/pro': (200, penggunaJson(pro: true)),
      'GET /admin/galat': (
        200,
        [
          {
            'id': 1,
            'sumber': 'SERVER',
            'pesan': '500 Gagal mengakses database.',
            'rincian': 'database: tabel hilang',
            'lokasi': 'GET /api/channel',
            'versi_app': null,
            'platform': null,
            'email': null,
            'dibuat_pada': '2026-12-10T01:00:00Z',
          },
        ],
      ),
      'GET /admin/log': (
        200,
        [
          {
            'id': 1,
            'admin': 'ani@takar.id',
            'aksi': 'BERI_PRO',
            'target_email': 'budi@warung.id',
            'rincian': '+30 hari',
            'dibuat_pada': '2026-12-10T01:00:00Z',
          },
        ],
      ),
    });
    await tester.pumpWidget(halamanAdmin(server));
    await tunggu(tester);

    // Gerbang 2FA dulu: data admin belum dimuat sebelum kode benar.
    expect(find.text('Verifikasi 2 langkah'), findsOneWidget);
    expect(
      server.masuk.where((r) => r.url.path == '/api/admin/ringkasan'),
      isEmpty,
    );
    await tester.enterText(find.byKey(const Key('kode-2fa')), '123456');
    await tester.pump();
    await tester.tap(find.text('Lanjut'));
    await tunggu(tester);
    final kode = server.masuk.firstWhere(
      (r) => r.method == 'POST' && r.url.path == '/api/admin/2fa',
    );
    expect(jsonDecode(kode.body), {'kode': '123456'});

    expect(find.text('12'), findsOneWidget);
    expect(find.text('Pro aktif'), findsOneWidget);
    expect(find.text('budi@warung.id'), findsOneWidget);
    expect(find.text('Belum verifikasi'), findsOneWidget);

    // Cari: dikirim sebagai query (setelah jeda ketik)
    await tester.enterText(find.byType(TextField), 'budi warung');
    await tester.pump(const Duration(milliseconds: 500));
    await tunggu(tester);
    expect(server.masuk.last.url.queryParameters, {
      'cari': 'budi warung',
      'halaman': '0',
    });

    // Buka pengguna → beri Pro 30 hari
    await tester.tap(find.text('budi@warung.id'));
    await tunggu(tester);
    await ketuk(tester, 'Beri Pro 30 hari');
    final req = server.masuk.lastWhere((r) => r.method == 'POST');
    expect(req.url.path, '/api/admin/pengguna/7/pro');
    expect(jsonDecode(req.body), {'hari': 30});
    expect(find.text('Cabut Pro'), findsOneWidget);
    await ketuk(tester, 'Selesai');
    expect(find.text('PRO'), findsOneWidget);

    // Tab galat
    await ketuk(tester, 'Galat');
    expect(find.text('500 Gagal mengakses database.'), findsOneWidget);
    await ketuk(tester, '500 Gagal mengakses database.');
    expect(find.textContaining('database: tabel hilang'), findsOneWidget);
    await tester.tap(find.text('Tutup'));
    await tunggu(tester);

    // Tab jejak
    await ketuk(tester, 'Jejak');
    expect(find.text('Beri Pro (+30 hari)'), findsOneWidget);
    expect(find.textContaining('oleh ani@takar.id'), findsOneWidget);
  });
}
