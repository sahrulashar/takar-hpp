import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/desain.dart';
import '../../core/format_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// Daftar bahan: cari, filter kategori, harga & tanggal update.
class BahanPage extends ConsumerStatefulWidget {
  const BahanPage({super.key});

  @override
  ConsumerState<BahanPage> createState() => _BahanPageState();
}

class _BahanPageState extends ConsumerState<BahanPage> {
  String _cari = '';
  String? _kategori;

  List<Bahan> _saring(List<Bahan> semua) {
    final kata = _cari.trim().toLowerCase();
    return [
      for (final b in semua)
        if ((_kategori == null || b.kategori == _kategori) &&
            (kata.isEmpty || b.nama.toLowerCase().contains(kata)))
          b,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final bahan = ref.watch(daftarBahanProvider);
    final kategori = ref.watch(referensiProvider).value?.kategoriBahan ?? [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bahan'),
        actions: [
          if (bahan.value?.isNotEmpty ?? false)
            TextButton.icon(
              onPressed: () => context.push('/bahan/harga-pasar'),
              icon: const Icon(Icons.price_change_outlined),
              label: const Text('Update harga'),
            ),
        ],
      ),
      // Naik di atas navigasi bawah melayang.
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: ruangBawah(context)),
        child: FloatingActionButton.extended(
          onPressed: () => context.push('/bahan/baru'),
          icon: const Icon(Icons.add),
          label: const Text('Tambah bahan'),
        ),
      ),
      body: switch (bahan) {
        AsyncData(:final value) when value.isEmpty => ListView(
          children: [
            KeadaanKosong(
              ikon: Icons.inventory_2_outlined,
              pesan:
                  'Belum ada bahan. Mulai dengan menambahkan bahan yang '
                  'paling sering kamu beli.',
              aksi: FilledButton.icon(
                onPressed: () => context.push('/bahan/baru'),
                icon: const Icon(Icons.add),
                label: const Text('Tambah bahan pertama'),
              ),
            ),
          ],
        ),
        AsyncData(:final value) => _daftar(context, value, kategori),
        AsyncError(:final error) => TampilanGalat(
          galat: error,
          onCoba: () => ref.invalidate(daftarBahanProvider),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _daftar(BuildContext context, List<Bahan> semua, List<String> kat) {
    final tampil = _saring(semua);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(daftarBahanProvider.future),
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Cari bahan…',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) => setState(() => _cari = v),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final k in [null, ...kat])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(k ?? 'Semua'),
                        selected: _kategori == k,
                        onSelected: (_) => setState(() => _kategori = k),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (tampil.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Tidak ada bahan yang cocok.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(12, 4, 12, 96 + ruangBawah(context)),
            sliver: SliverList.builder(
              itemCount: tampil.length,
              itemBuilder: (context, i) => _KartuBahan(tampil[i]),
            ),
          ),
        ],
      ),
    );
  }
}

class _KartuBahan extends StatelessWidget {
  const _KartuBahan(this.b);

  final Bahan b;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final kemasan = b.namaKemasan == null ? '' : ' (${b.namaKemasan})';
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        title: Text(
          b.nama,
          style: tema.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          '${formatRupiah(b.hargaBeli)} / ${formatJumlah(b.jumlahBeli)} '
          '${b.satuanBeli}$kemasan\n'
          '${b.kategori} · diperbarui ${formatTanggalRelatif(b.diperbaruiPada)}',
        ),
        isThreeLine: true,
        trailing: b.susutPersen > 0
            ? Tooltip(
                message: 'Susut ${formatPersen(b.susutPersen)}',
                child: Chip(
                  label: Text('susut ${formatPersen(b.susutPersen)}'),
                  visualDensity: VisualDensity.compact,
                ),
              )
            : const Icon(Icons.chevron_right),
        onTap: () => context.push('/bahan/${b.id}'),
      ),
    );
  }
}
