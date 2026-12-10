import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takar/core/desain.dart';
import 'package:takar/features/bahan/bahan_form_page.dart';

import 'fase4_test.dart' show ServerTiruan, app;
import 'resep_tampilan_test.dart' show satuan;

/// Form bahan (design/layar/07): kategori, harga di kartu gelap, susut,
/// dan biaya per gram dari server.
void main() {
  setUpAll(() {
    pakaiGoogleFonts = false;
    latarBergerak = false;
    return initializeDateFormatting('id_ID');
  });

  testWidgets('biaya per gram dari server & isian wajib', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final server = ServerTiruan({
      'GET /referensi': {
        'satuan': [satuan('g', 'berat', 'g'), satuan('kg', 'berat', 'g')],
        'kategori_bahan': ['Bumbu', 'Protein', 'Lainnya'],
        'kategori_resep': ['Kue'],
      },
      'GET /bahan': <Object>[],
      'POST /hitung/biaya-bahan': {'biaya_per_satuan': 44.44, 'satuan': 'gram'},
    });
    await tester.pumpWidget(app(server.repo, const BahanFormPage()));
    await tester.pumpAndSettle();

    expect(find.text('Tambah bahan'), findsOneWidget);
    expect(find.text('Susut / terbuang'), findsOneWidget);
    expect(find.text('Simpan bahan'), findsOneWidget);

    await tester.tap(find.text('Bumbu'));
    // Isian: nama, harga, jumlah, kemasan.
    await tester.enterText(find.byType(TextField).at(1), '40000');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('40.000'), findsOneWidget);
    expect(
      find.text('Rp44,44 per gram yang terpakai di resep', findRichText: true),
      findsOneWidget,
    );
    final kirim = server.masuk.lastWhere(
      (r) => r.url.path.endsWith('biaya-bahan'),
    );
    final isi = jsonDecode(kirim.body) as Map<String, dynamic>;
    expect(isi['harga_beli'], 40000);
    expect(isi['satuan_beli'], 'kg');
    expect(isi['kategori'], 'Bumbu');

    // Nama belum diisi → tidak dikirim, ada pesan.
    await tester.tap(find.text('Simpan bahan'));
    await tester.pump();
    expect(find.text('Isi nama bahan'), findsOneWidget);
    expect(
      server.masuk.where(
        (r) => r.url.path.endsWith('/bahan') && r.method == 'POST',
      ),
      isEmpty,
    );
  });
}
