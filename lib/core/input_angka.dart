import 'package:flutter/services.dart';

import 'format_angka.dart';

/// Rupiah diketik dengan pemisah ribuan otomatis: "14000" tampil "14.000".
class RupiahInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digit = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digit.isEmpty) return TextEditingValue.empty;
    // Rp1 triliun = 13 digit, batas server.
    if (digit.length > 13) return oldValue;
    final teks = formatJumlah(int.parse(digit));
    return TextEditingValue(
      text: teks,
      selection: TextSelection.collapsed(offset: teks.length),
    );
  }
}

/// Hanya angka, titik, dan koma untuk isian jumlah ("0,5", "1.000").
final jumlahInputFormatter = FilteringTextInputFormatter.allow(
  RegExp(r'[0-9.,]'),
);

/// "14.000" → 14000. Kosong/tidak valid → null.
int? parseRupiah(String teks) {
  final digit = teks.replaceAll(RegExp(r'[^0-9]'), '');
  return digit.isEmpty ? null : int.tryParse(digit);
}

/// Membaca jumlah gaya Indonesia maupun internasional:
/// "0,5" → 0.5, "1.000" → 1000, "1.000,5" → 1000.5, "2.5" → 2.5.
double? parseJumlah(String teks) {
  var t = teks.trim().replaceAll(' ', '');
  if (t.isEmpty) return null;
  if (t.contains(',')) {
    // Koma = desimal, titik = pemisah ribuan.
    t = t.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(t)) {
    // "1.000" / "25.000" = ribuan.
    t = t.replaceAll('.', '');
  }
  return double.tryParse(t);
}

/// Nilai awal isian jumlah: 250 → "250", 0.5 → "0,5".
String teksJumlah(num nilai) => formatJumlah(nilai).replaceAll('.', '');

/// Batas jumlah/kuantitas yang diterima server (1 miliar).
const jumlahMaks = 1000000000;

/// Validasi isian jumlah wajib: lebih dari 0 dan tidak terlalu besar.
String? cekJumlahWajib(String? teks, {String kosong = 'Isi jumlah'}) {
  final n = parseJumlah(teks ?? '');
  if (n == null || n <= 0) return kosong;
  if (n > jumlahMaks) return 'Jumlah terlalu besar';
  return null;
}

/// Batasi panjang teks sesuai kolom di server.
TextInputFormatter batasHuruf(int maks) =>
    LengthLimitingTextInputFormatter(maks);
