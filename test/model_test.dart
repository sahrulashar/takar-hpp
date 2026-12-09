import 'package:flutter_test/flutter_test.dart';
import 'package:takar/core/model.dart';

void main() {
  test('RincianHpp dari JSON server (Nastar)', () {
    final h = RincianHpp.fromJson({
      'total_bahan': 49800,
      'biaya_per_batch': 5000,
      'biaya_per_porsi': 4500,
      'hpp_batch': 54800,
      'hpp_per_porsi': 18200,
      'komponen': [
        {
          'nama': 'Tepung terigu',
          'jenis': 'BAHAN',
          'biaya': 7000,
          'per_porsi': 1750,
          'persen_hpp': 9.62,
        },
        {
          'nama': 'Toples + label',
          'jenis': 'BIAYA_PER_PORSI',
          'biaya': 4500,
          'per_porsi': 4500,
          'persen_hpp': 24.73,
        },
      ],
    });
    expect(h.hppPerPorsi, 18200);
    expect(h.komponen.first.jenis, JenisKomponen.bahan);
    expect(h.komponen.last.jenis, JenisKomponen.biayaPerPorsi);
    expect(h.komponen.last.persenHpp, 24.73);
  });

  test('InputResep ke JSON sesuai format server', () {
    const r = InputResep(
      nama: 'Nastar',
      kategori: 'Kue',
      hasilJumlah: 4,
      hasilSatuan: 'toples',
      item: [ItemResep(bahanId: 3, nama: 'Mentega', jumlah: 250, satuan: 'g')],
      biayaLain: [
        BiayaLain(nama: 'Gas', nominal: 5000, basis: BasisBiaya.perBatch),
      ],
    );
    final j = r.toJson();
    expect(j['harga_jual'], isNull);
    expect(j['item'], [
      {'bahan_id': 3, 'sub_resep_id': null, 'jumlah': 250.0, 'satuan': 'g'},
    ]);
    expect((j['biaya_lain'] as List).first['basis'], 'PER_BATCH');
  });

  test('status margin & satuan sedimensi', () {
    expect(StatusMargin.dariKode('TIPIS'), StatusMargin.tipis);
    expect(StatusMargin.dariKode('???'), StatusMargin.belumAdaHarga);

    final ref = Referensi.fromJson({
      'satuan': [
        {
          'kode': 'g',
          'dimensi': 'berat',
          'satuan_dasar': 'g',
          'perkiraan': false,
        },
        {
          'kode': 'kg',
          'dimensi': 'berat',
          'satuan_dasar': 'g',
          'perkiraan': false,
        },
        {
          'kode': 'sdm',
          'dimensi': 'volume',
          'satuan_dasar': 'ml',
          'perkiraan': true,
        },
        {
          'kode': 'butir',
          'dimensi': 'jumlah',
          'satuan_dasar': 'pcs',
          'perkiraan': false,
        },
      ],
      'kategori_bahan': ['Lainnya'],
      'kategori_resep': ['Kue'],
    });
    expect(ref.satuanSedimensi('KG').map((s) => s.kode), ['g', 'kg']);
    expect(ref.cariSatuan('sdm')!.label, 'sdm ≈');
  });
}
