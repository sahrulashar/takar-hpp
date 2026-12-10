import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/desain.dart';
import '../../core/format_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// Daftar resep: HPP per porsi, harga jual, dan status margin.
class ResepPage extends ConsumerWidget {
  const ResepPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resep = ref.watch(daftarResepProvider);
    final namaUsaha = ref.watch(pengaturanProvider).value?.namaUsaha ?? '';
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Resep'),
            if (namaUsaha.isNotEmpty)
              Text(namaUsaha, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
      // Naik di atas navigasi bawah melayang.
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: ruangBawah(context)),
        child: FloatingActionButton.extended(
          onPressed: () => context.push('/resep/baru'),
          icon: const Icon(Icons.add),
          label: const Text('Resep baru'),
        ),
      ),
      body: switch (resep) {
        AsyncData(:final value) when value.isEmpty => ListView(
          children: [
            KeadaanKosong(
              ikon: Icons.menu_book_outlined,
              pesan:
                  'Belum ada resep. Masukkan bahan-bahanmu dulu di tab Bahan, '
                  'lalu susun resep pertamamu di sini.',
              aksi: FilledButton.icon(
                onPressed: () => context.push('/resep/baru'),
                icon: const Icon(Icons.add),
                label: const Text('Buat resep pertama'),
              ),
            ),
          ],
        ),
        AsyncData(:final value) => RefreshIndicator(
          onRefresh: () => ref.refresh(daftarResepProvider.future),
          child: ListView.builder(
            padding: EdgeInsets.fromLTRB(12, 4, 12, 96 + ruangBawah(context)),
            itemCount: value.length,
            itemBuilder: (context, i) => _KartuResep(value[i]),
          ),
        ),
        AsyncError(:final error) => TampilanGalat(
          galat: error,
          onCoba: () => ref.invalidate(daftarResepProvider),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _KartuResep extends StatelessWidget {
  const _KartuResep(this.r);

  final RingkasanResep r;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final redup = tema.textTheme.bodyMedium?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/resep/${r.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      r.nama,
                      style: tema.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ChipStatus(r.status),
                ],
              ),
              Text(
                '${r.kategori} · hasil ${formatJumlah(r.hasilJumlah)} '
                '${r.hasilSatuan}',
                style: redup,
              ),
              const SizedBox(height: 12),
              if (r.galat != null)
                Text(
                  r.galat!,
                  style: tema.textTheme.bodyMedium?.copyWith(
                    color: tema.colorScheme.error,
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: _Angka(
                        label: 'HPP per ${r.hasilSatuan}',
                        nilai: formatRupiah(r.hppPerPorsi ?? 0),
                      ),
                    ),
                    Expanded(
                      child: _Angka(
                        label: 'Harga jual',
                        nilai: r.hargaJual == null
                            ? 'Belum diisi'
                            : formatRupiah(r.hargaJual!),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Angka extends StatelessWidget {
  const _Angka({required this.label, required this.nilai});

  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: tema.textTheme.labelMedium?.copyWith(
            color: tema.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          nilai,
          style: tema.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
