import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takar/core/desain.dart';
import 'package:takar/features/resep/resep_editor_page.dart';
import 'package:takar/features/resep/resep_page.dart';

import 'detail_resep_test.dart' show resepNastar, komponen;
import 'fase4_test.dart' show ServerTiruan, app;

/// Tampilan daftar resep & editor resep (design/layar/03 dan 05).

Map<String, Object?> ringkasan(
  int id,
  String nama,
  String kategori,
  String status, {
  int? hpp = 10000,
  int? jual = 15000,
  double? margin = 33.3,
  String? galat,
}) => {
  'id': id,
  'nama': nama,
  'kategori': kategori,
  'hasil_jumlah': 1,
  'hasil_satuan': 'porsi',
  'harga_jual': jual,
  'hpp_per_porsi': hpp,
  'status': status,
  'margin_aktual_persen': margin,
  'galat': galat,
};

Map<String, Object?> satuan(String kode, String dimensi, String dasar) => {
  'kode': kode,
  'dimensi': dimensi,
  'satuan_dasar': dasar,
  'perkiraan': false,
};

Map<String, Object?> bahan(int id, String nama, String kategori) => {
  'id': id,
  'nama': nama,
  'kategori': kategori,
  'harga_beli': 100000,
  'jumlah_beli': 1,
  'satuan_beli': 'kg',
  'nama_kemasan': null,
  'susut_persen': 0,
  'diperbarui_pada': '2026-12-01T00:00:00Z',
};

void main() {
  setUpAll(() {
    pakaiGoogleFonts = false;
    latarBergerak = false;
    return initializeDateFormatting('id_ID');
  });

  testWidgets('daftar resep: jumlah per status, filter kategori, label', (
    tester,
  ) async {
    final server = ServerTiruan({
      'GET /resep': [
        ringkasan(
          1,
          'Nastar',
          'Kue',
          'TIPIS',
          hpp: 19450,
          jual: 30500,
          margin: 36.2,
        ),
        ringkasan(
          2,
          'Es kopi susu',
          'Minuman',
          'RUGI',
          hpp: 12600,
          jual: 15000,
          margin: -4.2,
        ),
        ringkasan(3, 'Pisang epe', 'Makanan', 'AMAN', margin: 52),
        ringkasan(
          4,
          'Es pisang ijo',
          'Minuman',
          'BELUM_ADA_HARGA',
          hpp: 6200,
          jual: null,
          margin: null,
        ),
      ],
    });
    final semantik = tester.ensureSemantics();
    await tester.pumpWidget(app(server.repo, const ResepPage()));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('1 resep aman'), findsOneWidget);
    expect(find.bySemanticsLabel('1 resep tipis'), findsOneWidget);
    expect(find.bySemanticsLabel('1 resep rugi'), findsOneWidget);
    expect(find.text('Semua 4'), findsOneWidget);
    expect(find.text('Modal Rp19.450 · jual Rp30.500'), findsOneWidget);
    expect(find.text('Tipis 36%'), findsOneWidget);
    expect(find.text('Rugi −4%'), findsOneWidget);
    expect(find.text('Modal Rp6.200 · harga belum diisi'), findsOneWidget);
    expect(find.text('Belum'), findsOneWidget);

    await tester.tap(find.text('Minuman'));
    await tester.pumpAndSettle();
    expect(find.text('Nastar'), findsNothing);
    expect(find.text('Es kopi susu'), findsOneWidget);
    expect(find.text('Es pisang ijo'), findsOneWidget);
    semantik.dispose();
  });

  testWidgets('editor resep: baris bahan, biaya, dan bar modal + status', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final resep = {
      ...resepNastar(),
      'biaya_lain': [
        {'nama': 'Gas dan listrik', 'nominal': 5000, 'basis': 'PER_BATCH'},
        {'nama': 'Toples dan label', 'nominal': 4500, 'basis': 'PER_PORSI'},
      ],
    };
    final server = ServerTiruan({
      'GET /referensi': {
        'satuan': [
          satuan('g', 'berat', 'g'),
          satuan('kg', 'berat', 'g'),
          satuan('butir', 'jumlah', 'butir'),
        ],
        'kategori_bahan': ['Protein', 'Tepung & Gula', 'Minyak & Lemak'],
        'kategori_resep': ['Kue', 'Minuman'],
      },
      'GET /bahan': [
        bahan(1, 'Mentega', 'Minyak & Lemak'),
        bahan(2, 'Tepung terigu', 'Tepung & Gula'),
      ],
      'GET /resep/1': resep,
      'POST /hitung/hpp-draf': {
        'total_bahan': 64000,
        'biaya_per_batch': 5000,
        'biaya_per_porsi': 4500,
        'hpp_batch': 69000,
        'hpp_per_porsi': 21750,
        'komponen': [
          {...komponen('Mentega', 12500), 'biaya': 50000},
          {...komponen('Tepung terigu', 3500), 'biaya': 14000},
        ],
        'status': 'TIPIS',
        'margin_aktual_persen': 28.69,
      },
    });
    await tester.pumpWidget(app(server.repo, const ResepEditorPage(id: 1)));
    await tester.pumpAndSettle();

    expect(find.text('Edit resep'), findsOneWidget);
    expect(find.text('Simpan'), findsOneWidget);
    expect(find.text('Nastar'), findsOneWidget);
    expect(find.text('Kue'), findsOneWidget);
    expect(find.text('Hasil 1 adonan'), findsOneWidget);
    expect(find.text('Rp64.000 / adonan'), findsOneWidget);
    expect(find.text('Rp50.000'), findsOneWidget);
    expect(find.text('Rp14.000'), findsOneWidget);
    expect(find.text('Per adonan'), findsOneWidget);
    expect(find.text('Per toples'), findsWidgets);
    expect(find.text('Modal per toples · dihitung langsung'), findsOneWidget);
    expect(find.text('Rp21.750'), findsOneWidget);
    expect(find.text('Tipis 29%'), findsOneWidget);

    // Draf yang dikirim berisi isian sekarang.
    final draf = server.masuk.lastWhere((r) => r.url.path.endsWith('hpp-draf'));
    final isi = jsonDecode(draf.body) as Map<String, dynamic>;
    expect((isi['resep'] as Map)['biaya_lain'], hasLength(2));

    // Geser untuk menghapus bahan → dihitung ulang tanpa baris itu.
    await tester.drag(find.text('Mentega'), const Offset(-600, 0));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(find.text('Mentega'), findsNothing);
    final drafBaru = server.masuk.lastWhere(
      (r) => r.url.path.endsWith('hpp-draf'),
    );
    final item = (jsonDecode(drafBaru.body)['resep'] as Map)['item'] as List;
    // Tinggal tepung terigu (bahan id 2).
    expect(item.map((i) => i['bahan_id']), [2]);
  });
}
