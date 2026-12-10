import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../core/api_client.dart';
import '../../core/desain.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';
import 'langganan.dart';

/// Kirim berkas PDF ke aplikasi lain. Bisa diganti di test.
typedef BagikanPdf = Future<void> Function(Uint8List isi, String nama);

final bagikanPdfProvider = Provider<BagikanPdf>(
  (ref) => (isi, nama) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(isi, mimeType: 'application/pdf')],
        fileNameOverrides: [nama],
        subject: 'Kartu resep Takar',
      ),
    );
  },
);

/// Galat dari server karena fitur khusus Pro / batas paket gratis.
bool galatKhususPro(Object e) => e is ApiException && e.kode == 'KHUSUS_PRO';

/// Tampilkan alasan + ajakan upgrade. [pesan] biasanya dari server.
Future<void> tawarkanPro(BuildContext context, String pesan) async {
  final lihat = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(LucideIcons.sparkles),
      title: const Text('Fitur Takar Pro'),
      content: Text(pesan),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Nanti'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Lihat Pro'),
        ),
      ],
    ),
  );
  if (lihat == true && context.mounted) context.push('/pro');
}

/// Ekspor kartu resep sebagai PDF (Pro), lalu bagikan.
Future<void> eksporPdf(
  BuildContext context,
  WidgetRef ref,
  int id,
  String nama,
) async {
  if (!ref.read(isProProvider)) {
    return tawarkanPro(
      context,
      'Ekspor PDF khusus Pro. Upgrade untuk membagikan kartu resep lengkap '
      '(rincian HPP & harga saran per channel) sebagai PDF.',
    );
  }
  try {
    final isi = await ref.read(repoProvider).pdfResep(id);
    final berkas = nama
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    await ref.read(bagikanPdfProvider)(
      Uint8List.fromList(isi),
      'takar-${berkas.isEmpty ? 'resep' : berkas}.pdf',
    );
  } catch (e) {
    if (!context.mounted) return;
    if (galatKhususPro(e)) {
      ref.invalidate(akunProvider);
      return tawarkanPro(context, pesanGalat(e));
    }
    tampilkanPesan(context, pesanGalat(e), galat: true);
  }
}

/// Pengganti editor resep baru saat batas paket gratis tercapai.
class BatasResepGratis extends StatelessWidget {
  const BatasResepGratis({super.key, required this.batas});

  final int batas;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const IconTile(
              ikon: LucideIcons.bookLock,
              warna: TileWarna.kuning,
              ukuran: 64,
            ),
            const SizedBox(height: 16),
            Text(
              'Sudah $batas resep',
              style: gayaJudul(size: 22),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Paket gratis maksimal $batas resep. Upgrade ke Takar Pro untuk '
              'resep tanpa batas, atau hapus resep yang tidak dipakai.',
              style: gayaTeks(size: 14, color: AppColors.muted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => context.push('/pro'),
              icon: const Icon(LucideIcons.sparkles),
              label: const Text('Lihat Takar Pro'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Halaman paket Pro: manfaat, harga dari Google Play, beli & pulihkan.
class ProPage extends ConsumerWidget {
  const ProPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final akun = ref.watch(akunProvider).value;
    final pro = ref.watch(isProProvider);
    final produk = ref.watch(produkProProvider);
    final keadaan = ref.watch(pengelolaLanggananProvider);
    ref.listen(pengelolaLanggananProvider, (_, baru) {
      final pesan = baru.pesan;
      if (pesan != null && !baru.memproses) {
        tampilkanPesan(context, pesan, galat: baru.galat);
      }
    });

    final batas = akun?.batasResep ?? 5;
    final hari = akun?.hariRiwayat ?? 30;
    return Scaffold(
      backgroundColor: AppColors.page,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + ruangBawah(context)),
          children: [
            const KepalaHalaman(judul: 'Takar Pro'),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.ink,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.sparkles, color: AppColors.lime),
                      const SizedBox(width: 8),
                      Text(
                        pro ? 'Pro aktif' : 'Paket gratis',
                        style: gayaTeks(
                          weight: FontWeight.w700,
                          color: AppColors.lime,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    pro
                        ? 'Semua fitur terbuka'
                        : 'Buka semua fitur untuk usahamu',
                    style: gayaJudul(size: 24, color: Colors.white),
                  ),
                  if (pro && akun?.proSampai != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Berlaku sampai '
                      '${DateFormat('d MMMM y', 'id_ID').format(akun!.proSampai!.toLocal())}',
                      style: gayaTeks(size: 13, color: AppColors.onInkMuted),
                    ),
                  ],
                  if (!pro && akun != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${akun.jumlahResep} dari $batas resep terpakai',
                      style: gayaTeks(size: 13, color: AppColors.onInkMuted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            _Manfaat(
              ikon: LucideIcons.infinity,
              warna: TileWarna.lime,
              judul: 'Resep tanpa batas',
              isi: 'Paket gratis maksimal $batas resep.',
            ),
            const _Manfaat(
              ikon: LucideIcons.fileText,
              warna: TileWarna.oranye,
              judul: 'Ekspor kartu resep PDF',
              isi: 'Rincian HPP & harga saran per channel, siap dibagikan.',
            ),
            _Manfaat(
              ikon: LucideIcons.history,
              warna: TileWarna.biru,
              judul: 'Riwayat harga lengkap',
              isi: 'Paket gratis hanya $hari hari terakhir.',
            ),
            const SizedBox(height: 20),
            if (!pro)
              switch (produk) {
                AsyncData(value: final p?) => FilledButton(
                  onPressed: keadaan.memproses
                      ? null
                      : () => ref
                            .read(pengelolaLanggananProvider.notifier)
                            .beli(p),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                    backgroundColor: AppColors.ink,
                  ),
                  child: Text('Langganan ${p.harga} / bulan'),
                ),
                AsyncData() => Text(
                  'Langganan belum tersedia di HP ini. Pasang Takar dari '
                  'Google Play untuk berlangganan.',
                  textAlign: TextAlign.center,
                  style: gayaTeks(size: 13, color: AppColors.muted),
                ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            if (keadaan.memproses && keadaan.pesan != null) ...[
              const SizedBox(height: 12),
              Text(
                keadaan.pesan!,
                textAlign: TextAlign.center,
                style: gayaTeks(size: 13, color: AppColors.muted),
              ),
            ],
            const SizedBox(height: 8),
            TextButton(
              onPressed: keadaan.memproses
                  ? null
                  : () => ref.read(pengelolaLanggananProvider.notifier).pulihkan(),
              child: const Text('Pulihkan pembelian'),
            ),
            Text(
              'Langganan diperpanjang otomatis tiap bulan lewat Google Play dan '
              'bisa dibatalkan kapan saja di Play Store > Pembayaran & langganan.',
              textAlign: TextAlign.center,
              style: gayaTeks(size: 11, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _Manfaat extends StatelessWidget {
  const _Manfaat({
    required this.ikon,
    required this.warna,
    required this.judul,
    required this.isi,
  });

  final IconData ikon;
  final TileWarna warna;
  final String judul;
  final String isi;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          IconTile(ikon: ikon, warna: warna),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(judul, style: gayaTeks(weight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(isi, style: gayaTeks(size: 12, color: AppColors.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
