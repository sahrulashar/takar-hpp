import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takar/core/api_client.dart';
import 'package:takar/core/desain.dart';
import 'package:takar/core/takar_repo.dart';
import 'package:takar/features/bahan/bahan_page.dart';

/// Server tiruan: membalas sesuai path, seperti server Takar sungguhan.
TakarRepo repoTiruan(Map<String, Object> balasan, {int status = 200}) {
  final client = MockClient((req) async {
    final path = req.url.path.replaceFirst('/api', '');
    final isi = balasan[path];
    if (isi == null) {
      return http.Response(
        jsonEncode({'kode': 'TIDAK_DITEMUKAN', 'pesan': 'Tidak ada'}),
        404,
      );
    }
    return http.Response.bytes(utf8.encode(jsonEncode(isi)), status);
  });
  return TakarRepo(ApiClient(client: client, alamat: 'http://uji'));
}

const _referensi = {
  'satuan': <Object>[],
  'kategori_bahan': ['Tepung & Gula', 'Protein', 'Lainnya'],
  'kategori_resep': ['Kue'],
};

Widget _app(TakarRepo repo) => ProviderScope(
  retry: (_, _) => null,
  overrides: [repoProvider.overrideWithValue(repo)],
  child: const MaterialApp(home: BahanPage()),
);

void main() {
  setUpAll(() {
    pakaiGoogleFonts = false;
    latarBergerak = false;
    return initializeDateFormatting('id_ID');
  });

  testWidgets('menampilkan bahan, bisa dicari & difilter', (tester) async {
    final kemarin = DateTime.now().toUtc().subtract(const Duration(days: 1));
    Map<String, Object?> bahan(
      int id,
      String nama,
      String kategori,
      int harga,
      num jumlah,
      String satuan,
    ) => {
      'id': id,
      'nama': nama,
      'kategori': kategori,
      'harga_beli': harga,
      'jumlah_beli': jumlah,
      'satuan_beli': satuan,
      'nama_kemasan': null,
      'susut_persen': 0,
      'diperbarui_pada': kemarin.toIso8601String(),
    };
    await tester.pumpWidget(
      _app(
        repoTiruan({
          '/referensi': _referensi,
          '/bahan': [
            bahan(1, 'Telur', 'Protein', 2000, 1, 'butir'),
            bahan(2, 'Tepung terigu', 'Tepung & Gula', 14000, 1, 'kg'),
          ],
        }),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Telur'), findsOneWidget);
    expect(find.text('Rp14.000 / kg · kemarin'), findsOneWidget);
    expect(find.text('Rp2.000 / butir · kemarin'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'tepung');
    await tester.pump();
    expect(find.text('Telur'), findsNothing);
    expect(find.text('Tepung terigu'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text('Protein'));
    await tester.pump();
    expect(find.text('Telur'), findsOneWidget);
    expect(find.text('Tepung terigu'), findsNothing);
  });

  testWidgets('daftar kosong memberi arahan', (tester) async {
    await tester.pumpWidget(
      _app(repoTiruan({'/referensi': _referensi, '/bahan': <Object>[]})),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Belum ada bahan. Mulai dengan menambahkan'),
      findsOneWidget,
    );
  });

  testWidgets('error server ditampilkan dengan tombol coba lagi', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        repoTiruan({
          '/referensi': _referensi,
          '/bahan': {'kode': 'DATABASE', 'pesan': 'Gagal mengakses database.'},
        }, status: 500),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Gagal mengakses database.'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
  });
}
