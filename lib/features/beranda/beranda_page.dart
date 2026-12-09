import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// Dashboard: ringkasan status resep, bahan yang harganya naik, tombol update harga.
class BerandaPage extends ConsumerWidget {
  const BerandaPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboard = ref.watch(dashboardProvider);
    final nama = dashboard.value?.namaUsaha ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(nama.isEmpty ? 'Beranda' : nama)),
      body: switch (dashboard) {
        AsyncData(:final value) => RefreshIndicator(
          onRefresh: () => ref.refresh(dashboardProvider.future),
          child: _isi(context, value),
        ),
        AsyncError(:final error) => TampilanGalat(
          galat: error,
          onCoba: () => ref.invalidate(dashboardProvider),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _isi(BuildContext context, Dashboard d) {
    if (d.jumlahBahan == 0 && d.jumlahResep == 0) {
      return ListView(
        children: [
          KeadaanKosong(
            ikon: Icons.waving_hand_outlined,
            pesan:
                'Selamat datang! Langkah pertama: catat bahan yang paling sering '
                'kamu beli beserta harganya. Setelah itu buat resep pertamamu.',
            aksi: FilledButton.icon(
              onPressed: () => context.push('/bahan/baru'),
              icon: const Icon(Icons.add),
              label: const Text('Tambah bahan pertama'),
            ),
          ),
        ],
      );
    }
    final tema = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: _KartuJumlah(
                label: 'Resep',
                jumlah: d.jumlahResep,
                warna: tema.colorScheme.primary,
                onTap: () => context.go('/resep'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KartuJumlah(
                label: 'Rugi',
                jumlah: d.jumlahRugi,
                warna: warnaStatus(StatusMargin.rugi, tema.colorScheme),
                onTap: () => context.go('/resep'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KartuJumlah(
                label: 'Tipis',
                jumlah: d.jumlahTipis,
                warna: warnaStatus(StatusMargin.tipis, tema.colorScheme),
                onTap: () => context.go('/resep'),
              ),
            ),
          ],
        ),
        if (d.jumlahResep == 0) ...[
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Belum ada resep'),
              subtitle: const Text(
                'Bahan sudah ada. Sekarang buat resep pertamamu untuk tahu HPP-nya.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/resep/baru'),
            ),
          ),
        ] else if (d.jumlahBelumAdaHarga > 0) ...[
          const SizedBox(height: 4),
          Text(
            '${d.jumlahBelumAdaHarga} resep belum punya harga jual.',
            style: tema.textTheme.bodySmall?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: d.jumlahBahan == 0
              ? null
              : () => context.push('/bahan/harga-pasar'),
          icon: const Icon(Icons.price_change_outlined),
          label: const Text('Update harga pasar hari ini'),
        ),
        if (d.perluPerhatian.isNotEmpty) ...[
          const JudulBagian('Perlu perhatian'),
          for (final r in d.perluPerhatian) _KartuResep(r),
        ],
        const JudulBagian('Bahan yang harganya naik'),
        Text(
          '7 hari terakhir',
          style: tema.textTheme.bodySmall?.copyWith(
            color: tema.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        if (d.bahanNaik.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Tidak ada bahan yang naik minggu ini. Kalau baru belanja, '
              'catat harganya lewat tombol "Update harga pasar hari ini".',
            ),
          )
        else
          Card(
            child: Column(
              children: [
                for (final (i, b) in d.bahanNaik.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  _BarisNaik(b),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _KartuJumlah extends StatelessWidget {
  const _KartuJumlah({
    required this.label,
    required this.jumlah,
    required this.warna,
    required this.onTap,
  });

  final String label;
  final int jumlah;
  final Color warna;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: tema.textTheme.labelLarge),
              Text(
                '$jumlah',
                style: tema.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: jumlah == 0 && label != 'Resep'
                      ? tema.colorScheme.outline
                      : warna,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KartuResep extends StatelessWidget {
  const _KartuResep(this.r);

  final RingkasanResep r;

  @override
  Widget build(BuildContext context) {
    final hpp = r.hppPerPorsi == null ? '-' : formatRupiah(r.hppPerPorsi!);
    final jual = r.hargaJual == null ? '-' : formatRupiah(r.hargaJual!);
    return Card(
      child: ListTile(
        title: Text(r.nama),
        subtitle: Text('HPP $hpp · jual $jual per ${r.hasilSatuan}'),
        trailing: ChipStatus(r.status),
        onTap: () => context.push('/resep/${r.id}'),
      ),
    );
  }
}

class _BarisNaik extends StatelessWidget {
  const _BarisNaik(this.b);

  final BahanNaik b;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final merah = warnaStatus(StatusMargin.rugi, tema.colorScheme);
    return ListTile(
      title: Text(b.nama),
      subtitle: Text(
        '${formatRupiah(b.hargaLama)} → ${formatRupiah(b.hargaBaru)} '
        '/ ${formatJumlah(b.jumlahBeli)} ${b.satuanBeli}',
      ),
      trailing: Text(
        '+${formatPersen(b.persenNaik)}',
        style: tema.textTheme.titleMedium?.copyWith(
          color: merah,
          fontWeight: FontWeight.w700,
        ),
      ),
      onTap: () => context.push('/bahan/${b.bahanId}'),
    );
  }
}
