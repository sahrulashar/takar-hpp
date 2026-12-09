import 'package:intl/intl.dart';

final _rupiah = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp',
  decimalDigits: 0,
);
final _jumlah = NumberFormat.decimalPattern('id_ID');

/// 12500 → "Rp12.500"
String formatRupiah(num nilai) => _rupiah.format(nilai);

/// 1000 → "1.000", 0.5 → "0,5"
String formatJumlah(num nilai) => _jumlah.format(nilai);
