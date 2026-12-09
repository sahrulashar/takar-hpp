import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'model.dart';

/// Pesan yang aman ditampilkan ke pengguna untuk error apa pun.
String pesanGalat(Object e) =>
    e is ApiException ? e.pesan : 'Terjadi kesalahan. Coba lagi sebentar lagi.';

void tampilkanPesan(BuildContext context, String pesan, {bool galat = false}) {
  final warna = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(pesan),
        backgroundColor: galat ? warna.error : null,
      ),
    );
}

Future<bool> konfirmasi(
  BuildContext context, {
  required String judul,
  required String isi,
  required String tombol,
}) async {
  final ya = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(judul),
      content: Text(isi),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          child: Text(tombol),
        ),
      ],
    ),
  );
  return ya ?? false;
}

/// Error saat memuat data, dengan tombol coba lagi.
class TampilanGalat extends StatelessWidget {
  const TampilanGalat({super.key, required this.galat, required this.onCoba});

  final Object galat;
  final VoidCallback onCoba;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off, size: 56, color: tema.colorScheme.error),
            const SizedBox(height: 16),
            Text(
              pesanGalat(galat),
              textAlign: TextAlign.center,
              style: tema.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onCoba,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba lagi'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Daftar kosong: selalu beri arahan langkah berikutnya.
class KeadaanKosong extends StatelessWidget {
  const KeadaanKosong({
    super.key,
    required this.ikon,
    required this.pesan,
    this.aksi,
  });

  final IconData ikon;
  final String pesan;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 64, 32, 32),
      child: Column(
        children: [
          Icon(ikon, size: 64, color: tema.colorScheme.outline),
          const SizedBox(height: 16),
          Text(
            pesan,
            textAlign: TextAlign.center,
            style: tema.textTheme.bodyLarge,
          ),
          if (aksi != null) ...[const SizedBox(height: 20), aksi!],
        ],
      ),
    );
  }
}

Color warnaStatus(StatusMargin status, ColorScheme warna) => switch (status) {
  StatusMargin.aman => const Color(0xFF2E7D32),
  StatusMargin.tipis => const Color(0xFFE65100),
  StatusMargin.rugi => const Color(0xFFC62828),
  StatusMargin.belumAdaHarga => warna.outline,
};

class ChipStatus extends StatelessWidget {
  const ChipStatus(this.status, {super.key});

  final StatusMargin status;

  @override
  Widget build(BuildContext context) {
    final warna = warnaStatus(status, Theme.of(context).colorScheme);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: warna.withValues(alpha: 0.5)),
      ),
      child: Text(
        status.label.toUpperCase(),
        style: TextStyle(
          color: warna,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

/// Judul kecil untuk memisahkan bagian di form/detail.
class JudulBagian extends StatelessWidget {
  const JudulBagian(this.teks, {super.key, this.aksi});

  final String teks;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              teks,
              style: tema.textTheme.titleMedium?.copyWith(
                color: tema.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ?aksi,
        ],
      ),
    );
  }
}
