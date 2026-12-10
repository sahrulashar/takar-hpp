import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takar/core/desain.dart';
import 'package:takar/core/model.dart';
import 'package:takar/core/sesi.dart';
import 'package:takar/features/akun/bagian_akun.dart';

import 'fase5_test.dart' show pengaturan;
import 'fase7_test.dart';

Future<void> ketuk(WidgetTester tester, String teks) async {
  await tester.ensureVisible(find.text(teks));
  await tester.pump();
  await tester.tap(find.text(teks));
  await tunggu(tester);
}

Map<String, Object?> body(Server server, String path) =>
    jsonDecode(server.masuk.lastWhere((r) => r.url.path == '/api$path').body)
        as Map<String, Object?>;

Widget bagianAkun(Server server, TokenMemori token) => ProviderScope(
  retry: (_, _) => null,
  overrides: [
    server.repo,
    penyimpanTokenProvider.overrideWithValue(token),
    tokenAwalProvider.overrideWithValue(token.isi),
  ],
  child: const MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: BagianAkun())),
  ),
);

void main() {
  setUpAll(() {
    pakaiGoogleFonts = false;
    latarBergerak = false;
    return initializeDateFormatting('id_ID');
  });

  test(
    'akun dari server lama (tanpa kolom verifikasi) dianggap terverifikasi',
    () {
      expect(Akun.fromJson(akunJson()).emailTerverifikasi, isTrue);
      expect(
        Akun.fromJson({...akunJson(), 'email_terverifikasi': false})
            .emailTerverifikasi,
        isFalse,
      );
    },
  );

  testWidgets(
    'lupa sandi: minta kode, isi kode & sandi baru → langsung masuk',
    (tester) async {
      final server = Server({
        'POST /akun/lupa-sandi': (204, null),
        'POST /akun/reset-sandi': (
          200,
          {'token': 'tok-reset', 'akun': akunJson()},
        ),
        'GET /pengaturan': (200, pengaturan()),
      });
      final token = TokenMemori();
      await tester.pumpWidget(aplikasi(server, token));
      await tunggu(tester);

      await ketuk(tester, 'Lupa kata sandi?');
      expect(find.text('Lupa kata sandi'), findsOneWidget);
      // Email kosong ditolak di HP
      await ketuk(tester, 'Kirim kode');
      expect(find.text('Email wajib diisi'), findsOneWidget);
      expect(server.masuk, isEmpty);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'nama@contoh.com'),
        ' ani@takar.id ',
      );
      await ketuk(tester, 'Kirim kode');
      expect(body(server, '/akun/lupa-sandi'), {'email': 'ani@takar.id'});
      expect(find.text('Buat kata sandi baru'), findsOneWidget);
      expect(
        find.textContaining('Kode dikirim ke ani@takar.id'),
        findsOneWidget,
      );
      // Kirim ulang baru boleh setelah jeda
      expect(
        find.textContaining(RegExp(r'^Kirim ulang kode \(\d+\)$')),
        findsOneWidget,
      );

      await tester.enterText(
        find.widgetWithText(TextFormField, '6 angka'),
        '12345',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Minimal 8 karakter'),
        'sandibaru123',
      );
      await ketuk(tester, 'Simpan & masuk');
      expect(find.text('Masukkan 6 angka dari email'), findsOneWidget);
      expect(server.masuk.length, 1);

      await tester.enterText(
        find.widgetWithText(TextFormField, '6 angka'),
        '123456',
      );
      await ketuk(tester, 'Simpan & masuk');
      expect(body(server, '/akun/reset-sandi'), {
        'email': 'ani@takar.id',
        'kode': '123456',
        'sandi_baru': 'sandibaru123',
      });
      expect(token.isi, 'tok-reset');
      expect(find.text('Buat kata sandi baru'), findsNothing);
    },
  );

  testWidgets('kode salah: pesan server tampil, tetap di langkah kode', (
    tester,
  ) async {
    final server = Server({
      'POST /akun/lupa-sandi': (204, null),
      'POST /akun/reset-sandi': (
        422,
        {
          'kode': 'KODE_TIDAK_SAH',
          'pesan':
              'Kode salah atau sudah kedaluwarsa. Minta kode baru jika perlu.',
        },
      ),
    });
    final token = TokenMemori();
    await tester.pumpWidget(aplikasi(server, token));
    await tunggu(tester);
    await ketuk(tester, 'Lupa kata sandi?');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'nama@contoh.com'),
      'ani@takar.id',
    );
    await ketuk(tester, 'Kirim kode');
    await tester.enterText(
      find.widgetWithText(TextFormField, '6 angka'),
      '000000',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Minimal 8 karakter'),
      'sandibaru123',
    );
    await ketuk(tester, 'Simpan & masuk');
    expect(
      find.textContaining('Kode salah atau sudah kedaluwarsa'),
      findsOneWidget,
    );
    expect(find.text('Buat kata sandi baru'), findsOneWidget);
    expect(token.isi, isNull);

    // Kembali ke halaman masuk
    await ketuk(tester, 'Kembali ke halaman masuk');
    expect(find.text('Masuk ke akunmu'), findsOneWidget);
  });

  testWidgets('pengaturan: email belum terverifikasi → verifikasi lewat kode', (
    tester,
  ) async {
    final server = Server({
      'GET /akun': (200, {...akunJson(), 'email_terverifikasi': false}),
      'POST /akun/verifikasi/kirim': (204, null),
      'POST /akun/verifikasi': (
        200,
        {...akunJson(), 'email_terverifikasi': true},
      ),
    });
    final token = TokenMemori()..isi = 'tok';
    await tester.pumpWidget(bagianAkun(server, token));
    await tunggu(tester);

    await ketuk(tester, 'Verifikasi email');
    expect(find.textContaining('dikirim ke ani@takar.id'), findsOneWidget);
    await ketuk(tester, 'Kirim kode baru');
    expect(
      server.masuk.where((r) => r.url.path == '/api/akun/verifikasi/kirim'),
      hasLength(1),
    );

    // Sesudah diverifikasi server menjawab akun terverifikasi
    server.balasan['GET /akun'] = (200, akunJson());
    await tester.enterText(find.byType(TextField).last, '654321');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Verifikasi'));
    await tunggu(tester);
    expect(body(server, '/akun/verifikasi'), {'kode': '654321'});
    expect(find.text('Email terverifikasi'), findsOneWidget);
    expect(find.text('Verifikasi email'), findsNothing);
  });

  testWidgets('pengaturan: email sudah terverifikasi → tidak ada ajakan', (
    tester,
  ) async {
    final server = Server({
      'GET /akun': (200, {...akunJson(), 'email_terverifikasi': true}),
    });
    await tester.pumpWidget(bagianAkun(server, TokenMemori()..isi = 'tok'));
    await tunggu(tester);
    expect(find.text('ani@takar.id'), findsOneWidget);
    expect(find.text('Verifikasi email'), findsNothing);
  });
}
