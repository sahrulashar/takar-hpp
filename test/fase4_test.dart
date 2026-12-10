import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takar/core/api_client.dart';
import 'package:takar/core/desain.dart';
import 'package:takar/core/model.dart';
import 'package:takar/core/takar_repo.dart';
import 'package:takar/features/bahan/harga_pasar_page.dart';
import 'package:takar/features/beranda/beranda_page.dart';
import 'package:takar/features/resep/teks_bagikan.dart';

/// Contoh balasan `/resep/{id}/harga` untuk Nastar (angka dari bagian 7.8).
Map<String, Object?> hargaNastar() => {
  'resep_id': 1,
  'nama': 'Nastar',
  'hasil_jumlah': 4,
  'hasil_satuan': 'toples',
  'hpp_per_porsi': 18200,
  'target_margin_persen': 40.0,
  'pembulatan': 500,
  'harga_jual': 30500,
  'harga_jual_tersimpan': 30500,
  'analisis': {
    'potongan_komisi': 0,
    'untung_per_porsi': 12300,
    'margin_aktual_persen': 40.33,
    'food_cost_persen': 59.67,
  },
  'status': 'AMAN',
  'channel': [
    {
      'id': 1,
      'nama': 'Jual langsung',
      'komisi_persen': 0,
      'bawaan': true,
      'harga_saran': 30500,
      'untung_per_porsi': 12300,
      'galat': null,
    },
    {
      'id': 2,
      'nama': 'GoFood',
      'komisi_persen': 20,
      'bawaan': false,
      'harga_saran': 45500,
      'untung_per_porsi': 18200,
      'galat': null,
    },
    {
      'id': 3,
      'nama': 'GrabFood',
      'komisi_persen': 60,
      'bawaan': false,
      'harga_saran': null,
      'untung_per_porsi': null,
      'galat': 'Margin + komisi tidak boleh 100% atau lebih',
    },
  ],
};

Map<String, Object?> ringkasanNastar(String status) => {
  'id': 1,
  'nama': 'Nastar',
  'kategori': 'Kue',
  'hasil_jumlah': 4,
  'hasil_satuan': 'toples',
  'harga_jual': 30500,
  'hpp_per_porsi': 19450,
  'status': status,
  'margin_aktual_persen': 36.23,
  'galat': null,
};

Map<String, Object?> bahan(int id, String nama, int harga, String satuan) => {
  'id': id,
  'nama': nama,
  'kategori': 'Lainnya',
  'harga_beli': harga,
  'jumlah_beli': 1,
  'satuan_beli': satuan,
  'nama_kemasan': null,
  'susut_persen': 0,
  'diperbarui_pada': DateTime.now().toUtc().toIso8601String(),
};

/// Server tiruan yang juga mencatat permintaan yang masuk.
class ServerTiruan {
  ServerTiruan(this.balasan);

  final Map<String, Object?> balasan;
  final List<http.Request> masuk = [];

  TakarRepo get repo => TakarRepo(
    ApiClient(
      client: MockClient((req) async {
        masuk.add(req);
        final kunci = '${req.method} ${req.url.path.replaceFirst('/api', '')}';
        if (!balasan.containsKey(kunci)) {
          return http.Response(
            jsonEncode({'kode': 'TIDAK_DITEMUKAN', 'pesan': 'Tidak ada'}),
            404,
          );
        }
        return http.Response.bytes(
          utf8.encode(jsonEncode(balasan[kunci])),
          200,
        );
      }),
      alamat: 'http://uji',
    ),
  );
}

Widget app(TakarRepo repo, Widget halaman) => ProviderScope(
  retry: (_, _) => null,
  overrides: [repoProvider.overrideWithValue(repo)],
  child: MaterialApp(home: halaman),
);

void main() {
  setUpAll(() {
    pakaiGoogleFonts = false;
    latarBergerak = false;
    return initializeDateFormatting('id_ID');
  });

  test('inisial & sapaan beranda', () {
    expect(inisial('Kue Bu Ani'), 'KB');
    expect(inisial('dapur'), 'DA');
    expect(inisial('  '), 'T');
    expect(sapaan(DateTime(2026, 1, 1, 7)), 'Selamat pagi');
    expect(sapaan(DateTime(2026, 1, 1, 12)), 'Selamat siang');
    expect(sapaan(DateTime(2026, 1, 1, 16)), 'Selamat sore');
    expect(sapaan(DateTime(2026, 1, 1, 21)), 'Selamat malam');
    expect(sapaan(DateTime(2026, 1, 1, 2)), 'Selamat malam');
  });

  test('teks bagikan WhatsApp berisi HPP, harga jual, dan harga saran', () {
    final h = HargaResep.fromJson(hargaNastar());
    expect(h.channel[2].hargaSaran, isNull);
    final teks = teksBagikan(h, namaUsaha: 'Kue Bu Ani');
    expect(
      teks,
      '*Nastar*\n'
      'Kue Bu Ani\n'
      'Hasil 4 toples sekali masak\n'
      '\n'
      'HPP per toples: Rp18.200\n'
      'Harga jual: Rp30.500\n'
      'Untung per toples: Rp12.300 (margin 40,3%)\n'
      '\n'
      '*Harga saran* (target untung 40%)\n'
      '• Jual langsung: Rp30.500\n'
      '• GoFood (komisi 20%): Rp45.500\n'
      '• GrabFood (komisi 60%): belum bisa dihitung\n'
      '\n'
      '_Dihitung dengan Takar_',
    );
  });

  test('teks bagikan tanpa harga jual', () {
    final json = hargaNastar()
      ..['harga_jual'] = null
      ..['analisis'] = null
      ..['status'] = 'BELUM_ADA_HARGA';
    final teks = teksBagikan(HargaResep.fromJson(json));
    expect(teks, isNot(contains('Harga jual:')));
    expect(teks, contains('• Jual langsung: Rp30.500'));
  });

  testWidgets('dashboard: ringkasan, perlu perhatian, bahan naik', (
    tester,
  ) async {
    final server = ServerTiruan({
      'GET /dashboard': {
        'nama_usaha': 'Kue Bu Ani',
        'jumlah_bahan': 5,
        'jumlah_resep': 3,
        'jumlah_aman': 1,
        'jumlah_tipis': 1,
        'jumlah_rugi': 0,
        'jumlah_belum_ada_harga': 1,
        'target_margin_persen': 40.0,
        'margin_rata_rata_persen': 38.28,
        'contoh_margin': [36.23, 40.33],
        'perlu_perhatian': [
          {...ringkasanNastar('TIPIS'), 'alasan': 'Mentega naik 25%'},
        ],
        'bahan_naik': [
          {
            'bahan_id': 2,
            'nama': 'Mentega',
            'kategori': 'Minyak & Lemak',
            'harga_lama': 80000,
            'harga_baru': 100000,
            'jumlah_beli': 1,
            'satuan_beli': 'kg',
            'persen_naik': 25.0,
          },
        ],
      },
    });
    await tester.pumpWidget(
      app(server.repo, BerandaPage(sekarang: DateTime(2026, 12, 10, 8))),
    );
    await tester.pumpAndSettle();

    expect(find.text('Selamat pagi'), findsOneWidget);
    expect(find.text('Kue Bu Ani'), findsOneWidget);
    expect(find.text('KB'), findsOneWidget);
    // Angka margin bergulir sampai nilai akhirnya
    expect(find.text('38%'), findsOneWidget);
    expect(find.text('Target kamu 40% · 3 resep dipantau'), findsOneWidget);
    expect(find.text('1 aman'), findsOneWidget);
    expect(find.text('1 tipis'), findsOneWidget);
    expect(find.text('0 rugi'), findsOneWidget);
    expect(find.text('Update harga'), findsOneWidget);
    expect(find.text('Nastar'), findsOneWidget);
    expect(find.text('Mentega naik 25%'), findsOneWidget);
    expect(find.text('Tipis 36%'), findsOneWidget);
    expect(find.text('Mentega'), findsOneWidget);
    expect(find.text('+25%'), findsOneWidget);
  });

  testWidgets('dashboard kosong memberi arahan', (tester) async {
    final server = ServerTiruan({
      'GET /dashboard': {
        'nama_usaha': '',
        'jumlah_bahan': 0,
        'jumlah_resep': 0,
        'jumlah_aman': 0,
        'jumlah_tipis': 0,
        'jumlah_rugi': 0,
        'jumlah_belum_ada_harga': 0,
        'target_margin_persen': 40.0,
        'margin_rata_rata_persen': null,
        'contoh_margin': <Object>[],
        'perlu_perhatian': <Object>[],
        'bahan_naik': <Object>[],
      },
    });
    await tester.pumpWidget(app(server.repo, const BerandaPage()));
    await tester.pumpAndSettle();
    expect(find.text('Tambah bahan pertama'), findsOneWidget);
    expect(find.text('Usahamu'), findsOneWidget);
    // Kartu margin & aksi cepat belum tampil sebelum ada data.
    expect(find.text('Margin rata-rata menu'), findsNothing);
  });

  testWidgets('dashboard tanpa harga jual: margin "–" dan arahan', (
    tester,
  ) async {
    final server = ServerTiruan({
      'GET /dashboard': {
        'nama_usaha': 'Dapur',
        'jumlah_bahan': 3,
        'jumlah_resep': 1,
        'jumlah_aman': 0,
        'jumlah_tipis': 0,
        'jumlah_rugi': 0,
        'jumlah_belum_ada_harga': 1,
        'target_margin_persen': 40.0,
        'margin_rata_rata_persen': null,
        'contoh_margin': <Object>[],
        'perlu_perhatian': <Object>[],
        'bahan_naik': <Object>[],
      },
    });
    await tester.pumpWidget(app(server.repo, const BerandaPage()));
    await tester.pumpAndSettle();
    expect(find.text('–'), findsOneWidget);
    expect(
      find.textContaining('Belum ada resep yang punya harga jual'),
      findsOneWidget,
    );
    expect(find.textContaining('Tidak ada bahan yang naik'), findsOneWidget);
  });

  testWidgets('update harga massal mengirim yang berubah saja', (tester) async {
    final server = ServerTiruan({
      'GET /bahan': [
        bahan(1, 'Gula halus', 9000, 'kg'),
        bahan(2, 'Mentega', 80000, 'kg'),
      ],
      'POST /bahan/harga-massal': {
        'jumlah_diubah': 1,
        'resep': [
          {
            'resep_id': 1,
            'nama': 'Nastar',
            'hpp_lama': 18200,
            'hpp_baru': 19450,
            'margin_lama': 40.33,
            'margin_baru': 36.23,
            'status_lama': 'AMAN',
            'status_baru': 'TIPIS',
          },
        ],
      },
    });
    await tester.pumpWidget(app(server.repo, const HargaPasarPage()));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada harga yang diubah'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, '80.000'), '100000');
    await tester.pump();
    expect(find.text('100.000'), findsOneWidget);
    expect(find.textContaining('dulu Rp80.000'), findsOneWidget);
    expect(find.text('1 harga berubah'), findsOneWidget);
    // Pratinjau dampak dihitung server setelah berhenti mengetik.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('1 resep ikut terdampak'), findsOneWidget);
    final pratinjau = server.masuk.singleWhere((r) => r.method == 'POST');
    expect(jsonDecode(pratinjau.body)['pratinjau'], isTrue);

    await tester.tap(find.text('Simpan dan cek'));
    await tester.pumpAndSettle();

    final kirim = server.masuk.lastWhere((r) => r.method == 'POST');
    expect(jsonDecode(kirim.body), {
      'perubahan': [
        {'bahan_id': 2, 'harga_beli': 100000},
      ],
    });
    expect(find.text('1 harga bahan disimpan'), findsOneWidget);
    expect(find.text('Status resep berubah'), findsOneWidget);
    expect(find.text('HPP Rp18.200 → Rp19.450 · margin 36,2%'), findsOneWidget);
    expect(find.text('dulu aman'), findsOneWidget);
    expect(find.text('Tipis'), findsOneWidget);
  });

  testWidgets('harga kosong tidak bisa disimpan', (tester) async {
    final server = ServerTiruan({
      'GET /bahan': [bahan(2, 'Mentega', 80000, 'kg')],
    });
    await tester.pumpWidget(app(server.repo, const HargaPasarPage()));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '80.000'), '');
    await tester.pump();
    expect(find.textContaining('Isi harga'), findsOneWidget);
    expect(
      find.text('Ada harga yang kosong. Isi dulu sebelum menyimpan.'),
      findsOneWidget,
    );
  });
}
