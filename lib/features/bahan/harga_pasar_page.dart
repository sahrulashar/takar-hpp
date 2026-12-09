import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format_angka.dart';
import '../../core/input_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// "Update harga pasar hari ini": semua bahan dalam satu layar, harga langsung diedit,
/// lalu tampilkan resep yang terdampak.
class HargaPasarPage extends ConsumerStatefulWidget {
  const HargaPasarPage({super.key});

  @override
  ConsumerState<HargaPasarPage> createState() => _HargaPasarPageState();
}

class _HargaPasarPageState extends ConsumerState<HargaPasarPage> {
  final Map<int, TextEditingController> _harga = {};
  String _cari = '';
  bool _menyimpan = false;
  HasilHargaMassal? _hasil;

  @override
  void dispose() {
    for (final c in _harga.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _kontrol(Bahan b) => _harga.putIfAbsent(b.id, () {
    final c = TextEditingController(text: formatJumlah(b.hargaBeli));
    c.addListener(() => setState(() {}));
    return c;
  });

  /// id bahan → harga baru, hanya yang berubah.
  Map<int, int> _perubahan(List<Bahan> semua) => {
    for (final b in semua)
      if (_harga[b.id] case final c?)
        if (parseRupiah(c.text) case final h? when h != b.hargaBeli) b.id: h,
  };

  bool _adaKosong(List<Bahan> semua) => semua.any((b) {
    final c = _harga[b.id];
    if (c == null) return false;
    final h = parseRupiah(c.text);
    return h == null || h <= 0;
  });

  Future<void> _simpan(List<Bahan> semua) async {
    FocusScope.of(context).unfocus();
    setState(() => _menyimpan = true);
    try {
      final hasil = await ref
          .read(repoProvider)
          .updateHargaMassal(_perubahan(semua));
      segarkanData(ref);
      if (!mounted) return;
      setState(() {
        _hasil = hasil;
        _menyimpan = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _menyimpan = false);
      tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasil = _hasil;
    if (hasil != null) return _HasilUpdate(hasil: hasil);

    final bahan = ref.watch(daftarBahanProvider);
    final semua = bahan.value ?? const <Bahan>[];
    final berubah = _perubahan(semua);
    return PopScope(
      canPop: berubah.isEmpty,
      onPopInvokedWithResult: (sudah, _) async {
        if (sudah) return;
        final buang = await konfirmasi(
          context,
          judul: 'Buang perubahan?',
          isi: '${berubah.length} harga yang sudah diubah belum disimpan.',
          tombol: 'Buang',
        );
        if (buang && context.mounted) context.pop();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Update harga pasar')),
        body: switch (bahan) {
          AsyncData(:final value) when value.isEmpty => KeadaanKosong(
            ikon: Icons.inventory_2_outlined,
            pesan:
                'Belum ada bahan. Tambahkan bahan dulu, lalu harganya bisa '
                'diperbarui di sini setiap habis belanja.',
            aksi: FilledButton.icon(
              onPressed: () => context.push('/bahan/baru'),
              icon: const Icon(Icons.add),
              label: const Text('Tambah bahan'),
            ),
          ),
          AsyncData(:final value) => Column(
            children: [
              Expanded(child: _daftar(context, value)),
              _PanelSimpan(
                jumlah: berubah.length,
                adaKosong: _adaKosong(value),
                menyimpan: _menyimpan,
                onSimpan: () => _simpan(value),
              ),
            ],
          ),
          AsyncError(:final error) => TampilanGalat(
            galat: error,
            onCoba: () => ref.invalidate(daftarBahanProvider),
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }

  Widget _daftar(BuildContext context, List<Bahan> semua) {
    final kata = _cari.trim().toLowerCase();
    final tampil = [
      for (final b in semua)
        if (kata.isEmpty || b.nama.toLowerCase().contains(kata)) b,
    ];
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      itemCount: tampil.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ubah harga yang berbeda dari struk belanja hari ini. '
                  'Ukuran kemasan tetap sama.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Cari bahan…',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _cari = v),
                ),
              ],
            ),
          );
        }
        final b = tampil[i - 1];
        return _BarisHarga(bahan: b, kontrol: _kontrol(b));
      },
    );
  }
}

class _BarisHarga extends StatelessWidget {
  const _BarisHarga({required this.bahan, required this.kontrol});

  final Bahan bahan;
  final TextEditingController kontrol;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final baru = parseRupiah(kontrol.text);
    final kosong = baru == null || baru <= 0;
    final berubah = !kosong && baru != bahan.hargaBeli;
    final abu = tema.textTheme.bodySmall?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    return Card(
      color: berubah ? tema.colorScheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bahan.nama,
                    style: tema.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'per ${formatJumlah(bahan.jumlahBeli)} ${bahan.satuanBeli}'
                    '${bahan.namaKemasan == null ? '' : ' (${bahan.namaKemasan})'}',
                    style: abu,
                  ),
                  Text(
                    berubah
                        ? 'sebelumnya ${formatRupiah(bahan.hargaBeli)}'
                        : 'diperbarui ${formatTanggalRelatif(bahan.diperbaruiPada)}',
                    style: abu,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 150,
              child: TextField(
                controller: kontrol,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter()],
                textAlign: TextAlign.end,
                decoration: InputDecoration(
                  prefixText: 'Rp ',
                  isDense: true,
                  errorText: kosong ? 'Isi harga' : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PanelSimpan extends StatelessWidget {
  const _PanelSimpan({
    required this.jumlah,
    required this.adaKosong,
    required this.menyimpan,
    required this.onSimpan,
  });

  final int jumlah;
  final bool adaKosong;
  final bool menyimpan;
  final VoidCallback onSimpan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Material(
      color: tema.colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (adaKosong)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Ada harga yang kosong. Isi dulu sebelum menyimpan.',
                    style: TextStyle(color: tema.colorScheme.error),
                  ),
                ),
              FilledButton(
                onPressed: jumlah == 0 || adaKosong || menyimpan
                    ? null
                    : onSimpan,
                child: Text(
                  menyimpan
                      ? 'Menyimpan…'
                      : jumlah == 0
                      ? 'Belum ada harga yang diubah'
                      : 'Simpan $jumlah perubahan harga',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Setelah disimpan: resep mana yang statusnya berubah & HPP-nya ikut berubah.
class _HasilUpdate extends StatelessWidget {
  const _HasilUpdate({required this.hasil});

  final HasilHargaMassal hasil;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final statusBerubah = [
      for (final r in hasil.resep)
        if (r.statusBerubah) r,
    ];
    final hppSaja = [
      for (final r in hasil.resep)
        if (!r.statusBerubah) r,
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Harga diperbarui'),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Icon(Icons.check_circle, size: 56, color: tema.colorScheme.primary),
          const SizedBox(height: 8),
          Text(
            '${hasil.jumlahDiubah} harga bahan disimpan',
            textAlign: TextAlign.center,
            style: tema.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            hasil.resep.isEmpty
                ? 'Tidak ada resep yang HPP-nya berubah.'
                : '${hasil.resep.length} resep ikut berubah HPP-nya.',
            textAlign: TextAlign.center,
          ),
          if (statusBerubah.isNotEmpty) ...[
            const JudulBagian('Status resep berubah'),
            for (final r in statusBerubah) _KartuDampak(r),
          ],
          if (hppSaja.isNotEmpty) ...[
            const JudulBagian('HPP ikut berubah'),
            for (final r in hppSaja) _KartuDampak(r),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => context.pop(),
            child: const Text('Selesai'),
          ),
        ],
      ),
    );
  }
}

class _KartuDampak extends StatelessWidget {
  const _KartuDampak(this.d);

  final DampakResep d;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final margin = d.marginBaru == null
        ? ''
        : ' · margin ${formatPersen(d.marginBaru!)}';
    return Card(
      child: ListTile(
        title: Text(d.nama),
        subtitle: Text(
          'HPP ${formatRupiah(d.hppLama)} → ${formatRupiah(d.hppBaru)}$margin',
        ),
        trailing: d.statusBerubah
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'dulu ${d.statusLama.label.toLowerCase()}',
                    style: tema.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 2),
                  ChipStatus(d.statusBaru),
                ],
              )
            : ChipStatus(d.statusBaru),
        onTap: () => context.push('/resep/${d.resepId}'),
      ),
    );
  }
}
