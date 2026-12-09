import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:takar/core/format_angka.dart';
import 'package:takar/core/input_angka.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('parseJumlah', () {
    test('koma sebagai desimal', () {
      expect(parseJumlah('0,5'), 0.5);
      expect(parseJumlah('1.000,25'), 1000.25);
    });
    test('titik ribuan gaya Indonesia', () {
      expect(parseJumlah('1.000'), 1000);
      expect(parseJumlah('25.000'), 25000);
    });
    test('titik desimal gaya internasional', () {
      expect(parseJumlah('2.5'), 2.5);
      expect(parseJumlah('0.25'), 0.25);
    });
    test('kosong atau tidak valid', () {
      expect(parseJumlah(''), isNull);
      expect(parseJumlah('  '), isNull);
      expect(parseJumlah('1,2,3'), isNull);
    });
  });

  test('parseRupiah mengabaikan pemisah ribuan', () {
    expect(parseRupiah('14.000'), 14000);
    expect(parseRupiah('Rp 2.500'), 2500);
    expect(parseRupiah(''), isNull);
  });

  test('RupiahInputFormatter menambah titik ribuan', () {
    final f = RupiahInputFormatter();
    TextEditingValue ketik(String teks) => f.formatEditUpdate(
      TextEditingValue.empty,
      TextEditingValue(text: teks),
    );
    expect(ketik('14000').text, '14.000');
    expect(ketik('1250000').text, '1.250.000');
    expect(ketik('abc').text, '');
    expect(ketik('14000').selection.baseOffset, 6);
  });

  test('format rupiah, jumlah, persen', () {
    expect(formatRupiah(18200), 'Rp18.200');
    expect(formatRupiah(0), 'Rp0');
    expect(formatJumlah(1000), '1.000');
    expect(formatJumlah(0.5), '0,5');
    expect(formatPersen(59.67), '59,7%');
    expect(teksJumlah(250), '250');
    expect(teksJumlah(1000), '1000');
    expect(teksJumlah(0.25), '0,25');
  });

  test('tanggal relatif', () {
    final kini = DateTime(2026, 12, 10, 9);
    expect(
      formatTanggalRelatif(DateTime(2026, 12, 10, 1), sekarang: kini),
      'hari ini',
    );
    expect(
      formatTanggalRelatif(DateTime(2026, 12, 9, 23), sekarang: kini),
      'kemarin',
    );
    expect(
      formatTanggalRelatif(DateTime(2026, 12, 7), sekarang: kini),
      '3 hari lalu',
    );
    expect(
      formatTanggalRelatif(DateTime(2026, 11, 2), sekarang: kini),
      '2 Nov 2026',
    );
  });
}
