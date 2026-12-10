import '../akun/pro_page.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';
import 'bagian_harga.dart';
import 'teks_bagikan.dart';

/// Warna irisan pie, dipakai bergiliran.
const _warnaPie = [
  Color(0xFF9A5B2E),
  Color(0xFF2E7D8C),
  Color(0xFFE0A030),
  Color(0xFF6A4C93),
  Color(0xFF4C9A52),
  Color(0xFFD1495B),
  Color(0xFF3D5A80),
  Color(0xFFB5838D),
  Color(0xFF8D99AE),
  Color(0xFF00798C),
];

/// Detail resep: HPP batch & per porsi, komposisi biaya (pie), rincian.
class ResepDetailPage extends ConsumerWidget {
  const ResepDetailPage({super.key, required this.id});

  final int id;

  Future<void> _hapus(BuildContext context, WidgetRef ref, Resep r) async {
    final ya = await konfirmasi(
      context,
      judul: 'Hapus ${r.nama}?',
      isi: 'Resep ini akan dihapus permanen.',
      tombol: 'Hapus',
    );
    if (!ya || !context.mounted) return;
    try {
      await ref.read(repoProvider).hapusResep(r.id);
      segarkanData(ref);
      if (!context.mounted) return;
      tampilkanPesan(context, '${r.nama} dihapus');
      context.pop();
    } catch (e) {
      if (context.mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  Future<void> _bagikan(BuildContext context, WidgetRef ref) async {
    try {
      final harga = await ref.read(hargaResepProvider(id).future);
      final namaUsaha = ref.read(pengaturanProvider).value?.namaUsaha ?? '';
      await SharePlus.instance.share(
        ShareParams(
          text: teksBagikan(harga, namaUsaha: namaUsaha),
          subject: harga.nama,
        ),
      );
    } catch (e) {
      if (context.mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resep = ref.watch(resepProvider(id));
    final hpp = ref.watch(hppResepProvider(id));
    final r = resep.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(r?.nama ?? 'Resep'),
        actions: [
          if (r != null) ...[
            IconButton(
              tooltip: 'Bagikan ke WhatsApp',
              onPressed: hpp.hasValue ? () => _bagikan(context, ref) : null,
              icon: const Icon(Icons.share_outlined),
            ),
            IconButton(
              tooltip: 'Ekspor PDF',
              onPressed: () => eksporPdf(context, ref, id, r.nama),
              icon: const Icon(Icons.picture_as_pdf_outlined),
            ),
            IconButton(
              tooltip: 'Hitung balik modal',
              onPressed: () => context.push('/balik-modal?resep=$id'),
              icon: const Icon(Icons.flag_outlined),
            ),
            IconButton(
              tooltip: 'Ubah resep',
              onPressed: () => context.push('/resep/$id/ubah'),
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Hapus resep',
              onPressed: () => _hapus(context, ref, r),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ],
      ),
      body: switch (resep) {
        AsyncError(:final error) when r == null => TampilanGalat(
          galat: error,
          onCoba: () => ref.invalidate(resepProvider(id)),
        ),
        _ when r == null => const Center(child: CircularProgressIndicator()),
        _ => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(resepProvider(id));
            ref.invalidate(hppResepProvider(id));
            ref.invalidate(hargaResepProvider(id));
            try {
              await ref.read(hppResepProvider(id).future);
            } catch (_) {
              // Pesan galat sudah tampil di layar.
            }
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              Text(
                '${r.kategori} · hasil ${formatJumlah(r.hasilJumlah)} '
                '${r.hasilSatuan} sekali masak',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 12),
              ...switch (hpp) {
                AsyncData(:final value) => _isiHpp(context, r, value),
                AsyncError(:final error) => [_KartuGalat(pesanGalat(error))],
                _ => [
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
              },
              const JudulBagian('Isi resep'),
              for (final i in r.item)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    i.subResepId != null ? Icons.menu_book : Icons.circle,
                    size: i.subResepId != null ? 20 : 8,
                  ),
                  minLeadingWidth: 20,
                  title: Text(i.nama, style: const TextStyle(fontSize: 15)),
                  trailing: Text(
                    '${formatJumlah(i.jumlah)} ${i.satuan}',
                    style: const TextStyle(fontSize: 15),
                  ),
                ),
              if (r.item.isEmpty) const Text('Belum ada bahan.'),
            ],
          ),
        ),
      },
    );
  }

  List<Widget> _isiHpp(BuildContext context, Resep r, RincianHpp h) {
    return [
      Row(
        children: [
          Expanded(
            child: _KartuAngka(
              label: 'HPP per ${r.hasilSatuan}',
              nilai: formatRupiah(h.hppPerPorsi),
              utama: true,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _KartuAngka(
              label: 'HPP sekali masak',
              nilai: formatRupiah(h.hppBatch),
            ),
          ),
        ],
      ),
      BagianHarga(resepId: r.id),
      const JudulBagian('Komposisi biaya'),
      if (h.komponen.isEmpty)
        const Text('Belum ada biaya. Tambahkan bahan ke resep ini.')
      else ...[
        SizedBox(height: 220, child: _Pie(h.komponen)),
        const SizedBox(height: 12),
        for (final (i, k) in h.komponen.indexed) _BarisKomponen(i, k, r),
      ],
      const Divider(height: 32),
      _BarisTotal('Total bahan', formatRupiah(h.totalBahan)),
      if (h.biayaPerBatch > 0)
        _BarisTotal('Biaya lain per batch', formatRupiah(h.biayaPerBatch)),
      _BarisTotal('HPP sekali masak', formatRupiah(h.hppBatch), tebal: true),
      if (h.biayaPerPorsi > 0)
        _BarisTotal(
          'Biaya lain per ${r.hasilSatuan}',
          formatRupiah(h.biayaPerPorsi),
        ),
      _BarisTotal(
        'HPP per ${r.hasilSatuan}',
        formatRupiah(h.hppPerPorsi),
        tebal: true,
      ),
    ];
  }
}

class _KartuAngka extends StatelessWidget {
  const _KartuAngka({
    required this.label,
    required this.nilai,
    this.utama = false,
  });

  final String label;
  final String nilai;
  final bool utama;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final warnaIsi = utama
        ? tema.colorScheme.onPrimaryContainer
        : tema.colorScheme.onSurface;
    return Card(
      color: utama ? tema.colorScheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: tema.textTheme.labelLarge?.copyWith(color: warnaIsi),
            ),
            const SizedBox(height: 4),
            FittedBox(
              child: Text(
                nilai,
                style: tema.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: warnaIsi,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KartuGalat extends StatelessWidget {
  const _KartuGalat(this.pesan);

  final String pesan;

  @override
  Widget build(BuildContext context) {
    final warna = Theme.of(context).colorScheme;
    return Card(
      color: warna.errorContainer,
      child: ListTile(
        leading: Icon(Icons.error_outline, color: warna.onErrorContainer),
        title: Text(
          'HPP belum bisa dihitung',
          style: TextStyle(color: warna.onErrorContainer),
        ),
        subtitle: Text(pesan, style: TextStyle(color: warna.onErrorContainer)),
      ),
    );
  }
}

class _Pie extends StatelessWidget {
  const _Pie(this.komponen);

  final List<KomponenBiaya> komponen;

  @override
  Widget build(BuildContext context) {
    return PieChart(
      PieChartData(
        sectionsSpace: 2,
        centerSpaceRadius: 48,
        sections: [
          for (final (i, k) in komponen.indexed)
            PieChartSectionData(
              value: k.persenHpp,
              color: _warnaPie[i % _warnaPie.length],
              radius: 56,
              title: k.persenHpp >= 7 ? formatPersen(k.persenHpp) : '',
              titleStyle: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }
}

class _BarisKomponen extends StatelessWidget {
  const _BarisKomponen(this.urutan, this.k, this.r);

  final int urutan;
  final KomponenBiaya k;
  final Resep r;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final perPorsi = k.jenis == JenisKomponen.biayaPerPorsi;
    final keterangan = switch (k.jenis) {
      JenisKomponen.bahan => '',
      JenisKomponen.subResep => 'sub-resep · ',
      JenisKomponen.biayaPerBatch => 'biaya per batch · ',
      JenisKomponen.biayaPerPorsi => 'biaya per ${r.hasilSatuan} · ',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: _warnaPie[urutan % _warnaPie.length],
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(k.nama, style: tema.textTheme.bodyLarge),
                Text(
                  '$keterangan${formatPersen(k.persenHpp)} dari HPP',
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatRupiah(perPorsi ? k.perPorsi : k.biaya),
                style: tema.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (!perPorsi)
                Text(
                  '${formatRupiah(k.perPorsi)}/${r.hasilSatuan}',
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BarisTotal extends StatelessWidget {
  const _BarisTotal(this.label, this.nilai, {this.tebal = false});

  final String label;
  final String nilai;
  final bool tebal;

  @override
  Widget build(BuildContext context) {
    final gaya = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(fontWeight: tebal ? FontWeight.w700 : null);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: gaya)),
          Text(nilai, style: gaya),
        ],
      ),
    );
  }
}
