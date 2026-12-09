import 'package:intl/intl.dart';

final _rupiah = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp',
  decimalDigits: 0,
);
final _jumlah = NumberFormat('#,##0.####', 'id_ID');
final _persen = NumberFormat('#,##0.#', 'id_ID');
final _tanggal = DateFormat('d MMM yyyy', 'id_ID');

/// 12500 → "Rp12.500"
String formatRupiah(num nilai) => _rupiah.format(nilai);

/// 1000 → "1.000", 0.5 → "0,5"
String formatJumlah(num nilai) => _jumlah.format(nilai);

/// 59.67 → "59,7%"
String formatPersen(num nilai) => '${_persen.format(nilai)}%';

/// "hari ini", "kemarin", "3 hari lalu", atau "12 Des 2026".
String formatTanggalRelatif(DateTime waktu, {DateTime? sekarang}) {
  final kini = sekarang ?? DateTime.now();
  final hari = DateTime(kini.year, kini.month, kini.day);
  final lokal = waktu.toLocal();
  final selisih = hari
      .difference(DateTime(lokal.year, lokal.month, lokal.day))
      .inDays;
  if (selisih <= 0) return 'hari ini';
  if (selisih == 1) return 'kemarin';
  if (selisih < 7) return '$selisih hari lalu';
  return _tanggal.format(lokal);
}
