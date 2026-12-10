import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takar/core/alamat_server.dart';
import 'package:takar/core/desain.dart';
import 'package:takar/core/takar_repo.dart';
import 'package:takar/features/pengaturan/cadangan.dart';
import 'package:takar/features/pengaturan/pengaturan_akun_page.dart';
import 'package:takar/features/pengaturan/pengaturan_page.dart';

import 'fase4_test.dart' show ServerTiruan;
import 'fase5_test.dart' show pengaturan;
import 'fase7_test.dart' show akunJson;

final cadanganContoh = <String, Object?>{
  'format': 'takar-cadangan',
  'versi': 1,
  'dibuat_pada': '2026-12-10T03:00:00Z',
  'pengaturan': {
    'nama_usaha': 'Kue Bu Ani',
    'target_margin_persen': '40',
    'pembulatan': 500,
    'biaya_tetap_bulanan': 0,
    'onboarding_selesai': true,
  },
  'channel': <Object>[],
  'bahan': [
    {'id': 1, 'nama': 'Mentega'},
    {'id': 2, 'nama': 'Tepung'},
  ],
  'resep': [
    {'id': 1, 'nama': 'Nastar'},
  ],
};

ServerTiruan serverPengaturan() => ServerTiruan({
  'GET /pengaturan': pengaturan(),
  'GET /channel': [
    {'id': 1, 'nama': 'Jual langsung', 'komisi_persen': 0.0, 'bawaan': true},
  ],
  'GET /cadangan': cadanganContoh,
  'POST /cadangan': {'bahan': 2, 'resep': 1, 'channel': 0},
});

Widget halaman(
  ServerTiruan server, {
  BagikanBerkas? bagikan,
  PilihBerkas? pilih,
}) => ProviderScope(
  retry: (_, _) => null,
  overrides: [
    repoProvider.overrideWithValue(server.repo),
    if (bagikan != null) bagikanBerkasProvider.overrideWithValue(bagikan),
    if (pilih != null) pilihBerkasProvider.overrideWithValue(pilih),
  ],
  child: const MaterialApp(home: PengaturanPage()),
);

Future<void> ketuk(WidgetTester tester, String teks) async {
  final f = find.text(teks);
  await tester.scrollUntilVisible(
    f,
    200,
    scrollable: find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    pakaiGoogleFonts = false;
    latarBergerak = false;
    return initializeDateFormatting('id_ID');
  });

  test('alamat server dirapikan', () {
    expect(rapikanAlamat('192.168.1.5:8080'), 'http://192.168.1.5:8080');
    expect(rapikanAlamat(' http://pc.lan:8080/ '), 'http://pc.lan:8080');
    expect(rapikanAlamat('https://api.takar.id'), 'https://api.takar.id');
    expect(rapikanAlamat(''), isNull);
    expect(rapikanAlamat('ftp://pc:21'), isNull);
    expect(rapikanAlamat('pc:8080/api'), isNull);
  });

  testWidgets('lainnya: profil, hitungan, channel; ubah target', (
    tester,
  ) async {
    final server = ServerTiruan({
      'GET /pengaturan': pengaturan(),
      'PUT /pengaturan': {...pengaturan(), 'target_margin_persen': 45.0},
      'GET /channel': [
        {'id': 1, 'nama': 'Langsung', 'komisi_persen': 0.0, 'bawaan': true},
        {'id': 2, 'nama': 'GoFood', 'komisi_persen': 20.0, 'bawaan': false},
      ],
    });
    await tester.pumpWidget(halaman(server));
    await tester.pumpAndSettle();

    expect(find.text('Lainnya'), findsOneWidget);
    expect(find.text('Kue Bu Ani'), findsOneWidget);
    expect(find.text('KB'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);
    expect(find.text('Rp500'), findsOneWidget);
    expect(find.text('Rp1,5 jt'), findsOneWidget);
    expect(find.text('GoFood'), findsOneWidget);
    expect(find.text('20%'), findsOneWidget);

    await tester.tap(find.text('Target untung'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Slider), const Offset(40, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    final put = server.masuk.singleWhere((r) => r.method == 'PUT');
    final isi = jsonDecode(put.body) as Map<String, dynamic>;
    expect(isi['nama_usaha'], 'Kue Bu Ani');
    expect(num.parse('${isi['target_margin_persen']}'), greaterThan(40));
    expect(find.text('Pengaturan disimpan'), findsOneWidget);
  });

  testWidgets('pengaturan: akun, Pro, server, hapus akun', (tester) async {
    final server = ServerTiruan({'GET /akun': akunJson()});
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [repoProvider.overrideWithValue(server.repo)],
        child: const MaterialApp(home: PengaturanAkunPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pengaturan'), findsOneWidget);
    expect(find.text('ani@takar.id'), findsOneWidget);
    expect(find.text('Upgrade ke Pro'), findsOneWidget);
    expect(find.text('Ganti kata sandi'), findsOneWidget);
    expect(find.text('Verifikasi email'), findsNothing);
    await tester.scrollUntilVisible(find.text('Alamat server'), 200);
    expect(find.text('Alamat server'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Hapus akun & semua data'), 200);
    expect(find.text('Hapus akun & semua data'), findsOneWidget);
  });

  testWidgets('backup data: berkas JSON dibagikan', (tester) async {
    final server = serverPengaturan();
    final dibagikan = <(Uint8List, String)>[];
    await tester.pumpWidget(
      halaman(server, bagikan: (isi, nama) async => dibagikan.add((isi, nama))),
    );
    await tester.pumpAndSettle();
    await ketuk(tester, 'Backup data');

    expect(dibagikan, hasLength(1));
    final (isi, nama) = dibagikan.single;
    expect(nama, matches(RegExp(r'^takar-cadangan-\d{4}-\d{2}-\d{2}\.json$')));
    expect(jsonDecode(utf8.decode(isi)), cadanganContoh);
  });

  testWidgets('pulihkan: konfirmasi lalu data diganti', (tester) async {
    final server = serverPengaturan();
    await tester.pumpWidget(
      halaman(
        server,
        pilih: () async =>
            Uint8List.fromList(utf8.encode(jsonEncode(cadanganContoh))),
      ),
    );
    await tester.pumpAndSettle();
    await ketuk(tester, 'Pulihkan');

    expect(find.text('Pulihkan data dari cadangan?'), findsOneWidget);
    expect(find.textContaining('1 resep dan 2 bahan'), findsOneWidget);
    expect(find.textContaining('10 Des 2026'), findsOneWidget);

    // Batal: tidak ada yang dikirim
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(server.masuk.where((r) => r.method == 'POST'), isEmpty);

    await ketuk(tester, 'Pulihkan');
    await tester.tap(find.widgetWithText(TextButton, 'Pulihkan'));
    await tester.pumpAndSettle();
    final post = server.masuk.singleWhere((r) => r.method == 'POST');
    expect(post.url.path, '/api/cadangan');
    expect(jsonDecode(post.body), cadanganContoh);
    expect(find.text('Data dipulihkan: 1 resep, 2 bahan'), findsOneWidget);
  });

  testWidgets('pulihkan: berkas lain ditolak sebelum dikirim', (tester) async {
    final server = serverPengaturan();
    await tester.pumpWidget(
      halaman(
        server,
        pilih: () async => Uint8List.fromList(utf8.encode('bukan json')),
      ),
    );
    await tester.pumpAndSettle();
    await ketuk(tester, 'Pulihkan');
    expect(find.textContaining('bukan cadangan Takar'), findsOneWidget);
    expect(server.masuk.where((r) => r.method == 'POST'), isEmpty);
  });

  testWidgets('pulihkan: dibatalkan di pemilih berkas', (tester) async {
    final server = serverPengaturan();
    await tester.pumpWidget(halaman(server, pilih: () async => null));
    await tester.pumpAndSettle();
    await ketuk(tester, 'Pulihkan');
    expect(find.byType(AlertDialog), findsNothing);
  });
}
