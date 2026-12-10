import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takar/core/desain.dart';
import 'package:takar/features/resep/resep_detail_page.dart';

import 'fase4_test.dart' show ServerTiruan, app, hargaNastar;
import 'fase5_test.dart' show bepNastar, pengaturan;

/// Nastar contoh 7.8: modal Rp18.200 per toples, 4 toples per adonan.
Map<String, Object?> resepNastar() => {
  'id': 1,
  'nama': 'Nastar',
  'kategori': 'Kue',
  'hasil_jumlah': 4,
  'hasil_satuan': 'toples',
  'harga_jual': 30500,
  'catatan': null,
  'item': [
    {
      'bahan_id': 1,
      'sub_resep_id': null,
      'nama': 'Mentega',
      'jumlah': 500,
      'satuan': 'g',
    },
    {
      'bahan_id': 2,
      'sub_resep_id': null,
      'nama': 'Tepung terigu',
      'jumlah': 1,
      'satuan': 'kg',
    },
  ],
  'biaya_lain': [],
};

Map<String, Object?> komponen(
  String nama,
  int perPorsi, {
  String jenis = 'BAHAN',
}) => {
  'nama': nama,
  'jenis': jenis,
  'biaya': perPorsi * 4,
  'per_porsi': perPorsi,
  'persen_hpp': perPorsi * 100 / 18200,
};

Map<String, Object?> hppNastar() => {
  'total_bahan': 72800,
  'biaya_per_batch': 0,
  'biaya_per_porsi': 0,
  'hpp_batch': 72800,
  'hpp_per_porsi': 18200,
  'komponen': [
    komponen('Selai nanas', 3750),
    komponen('Mentega', 5000),
    komponen('Kemasan', 4500),
    komponen('Tepung terigu', 2500),
    komponen('Telur', 1500),
    komponen('Gula halus', 950),
  ],
};

Map<String, Object?> hargaTanpaJual() => {
  ...hargaNastar(),
  'harga_jual': null,
  'harga_jual_tersimpan': null,
  'analisis': null,
  'status': 'BELUM_ADA_HARGA',
};

Map<String, Object?> balasan({bool adaHarga = true}) => {
  'GET /resep/1': resepNastar(),
  'GET /resep/1/hpp': hppNastar(),
  'GET /resep/1/harga': adaHarga ? hargaNastar() : hargaTanpaJual(),
  'GET /resep/1/bep': adaHarga
      ? bepNastar()
      : {...bepNastar(), 'harga_jual': null, 'status': 'BELUM_ADA_HARGA'},
  'GET /bahan': [],
  'GET /pengaturan': pengaturan(),
  'PUT /resep/1/harga-jual': hargaNastar(),
};

void main() {
  setUpAll(() {
    pakaiGoogleFonts = false;
    latarBergerak = false;
    return initializeDateFormatting('id_ID');
  });

  Future<ServerTiruan> buka(WidgetTester tester, {bool adaHarga = true}) async {
    tester.view.physicalSize = const Size(390 * 3, 1600 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final server = ServerTiruan(balasan(adaHarga: adaHarga));
    await tester.pumpWidget(app(server.repo, const ResepDetailPage(id: 1)));
    await tester.pumpAndSettle();
    return server;
  }

  testWidgets('detail: modal, status, untung, balik modal, ke mana modalnya', (
    tester,
  ) async {
    await buka(tester);

    expect(find.text('Detail resep'), findsOneWidget);
    expect(find.text('Nastar'), findsOneWidget);
    expect(find.text('Kue · 4 toples per adonan'), findsOneWidget);
    expect(find.text('Modal per toples'), findsOneWidget);
    expect(find.text('Rp18.200'), findsOneWidget);
    expect(find.text('Aman 40%'), findsOneWidget);
    expect(find.text('Rp12.300'), findsOneWidget);
    expect(find.text('122 / bulan'), findsOneWidget);

    // 3 komponen terbesar, urut dari yang termahal, sisanya digabung
    expect(find.text('Mentega'), findsOneWidget);
    expect(find.text('Rp5.000'), findsOneWidget);
    expect(find.text('Kemasan'), findsOneWidget);
    expect(find.text('Selai nanas'), findsOneWidget);
    expect(find.text('Lainnya'), findsOneWidget);
    expect(find.text('Rp4.950'), findsOneWidget);
    expect(find.text('Telur'), findsNothing);

    expect(find.text('Jual langsung'), findsOneWidget);
    expect(find.text('Rp30.500'), findsOneWidget);
    expect(find.text('GoFood'), findsOneWidget);
    expect(find.text('Komisi 20%'), findsOneWidget);
    expect(find.text('Rp45.500'), findsOneWidget);
    expect(find.text('Bagikan ke WhatsApp'), findsOneWidget);
  });

  testWidgets('rincian lengkap: semua komponen, total, isi resep', (
    tester,
  ) async {
    await buka(tester);
    await tester.tap(find.text('Lihat rincian lengkap'));
    await tester.pumpAndSettle();

    expect(find.text('Telur'), findsOneWidget);
    expect(find.text('Gula halus'), findsOneWidget);
    expect(find.text('Modal sekali masak'), findsOneWidget);
    expect(find.text('Rp72.800'), findsWidgets);
    expect(find.text('Isi resep'), findsOneWidget);
    expect(find.text('500 g'), findsOneWidget);
    expect(find.text('Tutup rincian'), findsOneWidget);
  });

  testWidgets('belum ada harga jual: ketuk saran → harga jual disimpan', (
    tester,
  ) async {
    final server = await buka(tester, adaHarga: false);

    expect(find.text('Belum ada harga'), findsOneWidget);
    expect(find.text('Isi harga jual dulu'), findsNWidgets(2));
    expect(find.text('Ketuk untuk dipakai'), findsOneWidget);

    await tester.tap(find.text('Jual langsung'));
    await tester.pumpAndSettle();
    expect(find.text('Pakai Rp30.500?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Pakai'));
    await tester.pumpAndSettle();

    final put = server.masuk.where((r) => r.method == 'PUT').single;
    expect(put.url.path, '/api/resep/1/harga-jual');
    expect(jsonDecode(put.body), {'harga_jual': 30500});
  });
}
