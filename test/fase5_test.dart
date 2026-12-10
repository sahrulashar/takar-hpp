import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takar/core/desain.dart';
import 'package:takar/features/analisis/balik_modal_page.dart';
import 'package:takar/features/analisis/simulasi_page.dart';

import 'fase4_test.dart' show ServerTiruan, app, bahan, ringkasanNastar;

Map<String, Object?> pengaturan({int biayaTetap = 1500000}) => {
  'nama_usaha': 'Kue Bu Ani',
  'target_margin_persen': 40.0,
  'pembulatan': 500,
  'biaya_tetap_bulanan': biayaTetap,
  'onboarding_selesai': true,
};

/// Balasan `/resep/1/bep` untuk contoh 7.8.
Map<String, Object?> bepNastar({String status = 'BALIK_MODAL'}) => {
  'resep_id': 1,
  'nama': 'Nastar',
  'kategori': 'Kue',
  'hasil_satuan': 'toples',
  'hpp_per_porsi': 18200,
  'harga_jual': status == 'BALIK_MODAL' ? 30500 : 18000,
  'biaya_tetap_bulanan': 1500000,
  'hari_buka': 26,
  'status': status,
  'kontribusi_per_porsi': status == 'BALIK_MODAL' ? 12300 : -200,
  'porsi_per_bulan': status == 'BALIK_MODAL' ? 122 : null,
  'porsi_per_hari': status == 'BALIK_MODAL' ? 5 : null,
  'omzet_per_bulan': status == 'BALIK_MODAL' ? 3721000 : null,
};

void main() {
  setUpAll(() {
    pakaiGoogleFonts = false;
    latarBergerak = false;
    return initializeDateFormatting('id_ID');
  });

  testWidgets('balik modal: target per bulan, per hari, omzet', (tester) async {
    final server = ServerTiruan({
      'GET /pengaturan': pengaturan(),
      'GET /resep': [ringkasanNastar('AMAN')],
      'GET /resep/1/bep': bepNastar(),
    });
    await tester.pumpWidget(app(server.repo, const BalikModalPage()));
    await tester.pumpAndSettle();

    expect(find.text('Nastar'), findsOneWidget);
    expect(find.text('122'), findsOneWidget);
    expect(find.text('toples / bulan'), findsOneWidget);
    expect(find.text('26 kotak = 26 hari buka'), findsOneWidget);
    expect(find.text('± 5 toples'), findsOneWidget);
    expect(find.text('Rp3.721.000'), findsOneWidget);
    expect(find.textContaining('menyumbang Rp12.300'), findsOneWidget);
    expect(find.textContaining('toples ke-123'), findsOneWidget);

    final q = server.masuk.last.url.queryParameters;
    expect(q['biaya_tetap'], '1500000');
    expect(q['hari_buka'], '26');
    // Biaya tetap sama dengan yang tersimpan: tidak ada tombol simpan
    expect(find.textContaining('sebagai biaya tetap bulanan'), findsNothing);

    // Ubah hari buka → dihitung ulang dengan nilai baru
    await tester.enterText(find.byType(TextField).at(1), '30');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(server.masuk.last.url.queryParameters['hari_buka'], '30');
  });

  testWidgets('balik modal: harga di bawah HPP', (tester) async {
    final server = ServerTiruan({
      'GET /pengaturan': pengaturan(),
      'GET /resep': [ringkasanNastar('RUGI')],
      'GET /resep/1/bep': bepNastar(status: 'TIDAK_BALIK_MODAL'),
    });
    await tester.pumpWidget(app(server.repo, const BalikModalPage()));
    await tester.pumpAndSettle();
    expect(find.text('Tidak akan balik modal di harga ini'), findsOneWidget);
    expect(find.text('Atur harga jual'), findsOneWidget);
  });

  testWidgets('balik modal: biaya tetap belum diisi', (tester) async {
    final server = ServerTiruan({
      'GET /pengaturan': pengaturan(biayaTetap: 0),
      'GET /resep': [ringkasanNastar('AMAN')],
      'GET /resep/1/bep': {
        ...bepNastar(),
        'biaya_tetap_bulanan': 0,
        'porsi_per_bulan': 0,
        'porsi_per_hari': 0,
        'omzet_per_bulan': 0,
      },
    });
    await tester.pumpWidget(app(server.repo, const BalikModalPage()));
    await tester.pumpAndSettle();
    expect(find.textContaining('Isi biaya tetap bulanan'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '1500000');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(
      find.text('Simpan Rp1.500.000 sebagai biaya tetap bulanan'),
      findsOneWidget,
    );
  });

  testWidgets('simulasi: dampak resep, preset, pakai harga', (tester) async {
    final server = ServerTiruan({
      'GET /bahan': [bahan(2, 'Mentega', 80000, 'kg')],
      'GET /simulasi': {
        'bahan': bahan(2, 'Mentega', 80000, 'kg'),
        'persen': 20.0,
        'harga_baru': 96000,
        'resep': [
          {
            'resep_id': 1,
            'nama': 'Nastar',
            'kategori': 'Kue',
            'hpp_lama': 18200,
            'hpp_baru': 19200,
            'margin_lama': 40.33,
            'margin_baru': 37.12,
            'status_lama': 'AMAN',
            'status_baru': 'TIPIS',
          },
        ],
      },
      'POST /bahan/harga-massal': {'jumlah_diubah': 1, 'resep': <Object>[]},
    });
    await tester.pumpWidget(app(server.repo, const SimulasiPage()));
    await tester.pumpAndSettle();

    expect(find.text('Mentega'), findsOneWidget);
    expect(find.text('Sekarang Rp80.000 / kg'), findsOneWidget);
    expect(find.text('+20%'), findsWidgets);
    expect(find.text('Rp96.000'), findsOneWidget);
    expect(find.text('1 resep ikut terdampak'), findsOneWidget);
    expect(find.text('Nastar'), findsOneWidget);
    expect(
      find.text('HPP Rp18.200 → Rp19.200', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('40,3% → 37,1%'), findsOneWidget);
    expect(find.text('Tipis'), findsOneWidget);
    expect(server.masuk.last.url.queryParameters['persen'], '20.0');

    // Tombol cepat +50%
    await tester.tap(find.text('+50%').last);
    await tester.pumpAndSettle();
    expect(server.masuk.last.url.queryParameters['persen'], '50.0');

    // Kembali ke +20% (cocok dengan balasan), lalu pakai harganya
    await tester.tap(find.text('+20%').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pakai harga ini sebagai harga baru'));
    await tester.pumpAndSettle();
    expect(find.textContaining('jadi Rp96.000 / kg'), findsOneWidget);
    await tester.tap(find.text('Pakai harga ini'));
    await tester.pumpAndSettle();

    final post = server.masuk.singleWhere((r) => r.method == 'POST');
    expect(jsonDecode(post.body), {
      'perubahan': [
        {'bahan_id': 2, 'harga_beli': 96000},
      ],
    });
  });
}
