import '../../core/format_angka.dart';
import '../../core/model.dart';

/// Ringkasan resep untuk dibagikan ke WhatsApp (format tebal/miring ala WhatsApp).
/// Semua angka sudah dihitung server; di sini hanya disusun jadi teks.
String teksBagikan(HargaResep h, {String namaUsaha = ''}) {
  final satuan = h.hasilSatuan;
  final baris = <String>[
    '*${h.nama}*',
    if (namaUsaha.trim().isNotEmpty) namaUsaha.trim(),
    'Hasil ${formatJumlah(h.hasilJumlah)} $satuan sekali masak',
    '',
    'HPP per $satuan: ${formatRupiah(h.hppPerPorsi)}',
  ];
  final harga = h.hargaJual;
  final a = h.analisis;
  if (harga != null && a != null) {
    baris
      ..add('Harga jual: ${formatRupiah(harga)}')
      ..add(
        'Untung per $satuan: ${formatRupiah(a.untungPerPorsi)} '
        '(margin ${formatPersen(a.marginAktualPersen)})',
      );
  }
  baris
    ..add('')
    ..add(
      '*Harga saran* (target untung ${formatPersen(h.targetMarginPersen)})',
    );
  for (final c in h.channel) {
    final komisi = c.bawaan ? '' : ' (komisi ${formatPersen(c.komisiPersen)})';
    final nilai = c.hargaSaran == null
        ? 'belum bisa dihitung'
        : formatRupiah(c.hargaSaran!);
    baris.add('• ${c.nama}$komisi: $nilai');
  }
  baris
    ..add('')
    ..add('_Dihitung dengan Takar_');
  return baris.join('\n');
}
