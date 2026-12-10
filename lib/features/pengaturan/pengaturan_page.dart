import '../akun/bagian_akun.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/desain.dart';
import '../../core/format_angka.dart';
import '../../core/input_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';
import 'cadangan.dart';

/// Pengaturan usaha (nama, target margin, pembulatan) & channel jual beserta komisinya.
class PengaturanPage extends ConsumerStatefulWidget {
  const PengaturanPage({super.key});

  @override
  ConsumerState<PengaturanPage> createState() => _PengaturanPageState();
}

class _PengaturanPageState extends ConsumerState<PengaturanPage> {
  final _nama = TextEditingController();
  final _biayaTetap = TextEditingController();
  double _margin = 40;
  int _pembulatan = 500;
  Pengaturan? _asal;
  bool _menyimpan = false;

  @override
  void dispose() {
    _nama.dispose();
    _biayaTetap.dispose();
    super.dispose();
  }

  void _isiDari(Pengaturan p) {
    if (identical(_asal, p)) return;
    _asal = p;
    _nama.text = p.namaUsaha;
    _margin = p.targetMarginPersen.clamp(10, 70).roundToDouble();
    _pembulatan = p.pembulatan;
    _biayaTetap.text = p.biayaTetapBulanan == 0
        ? ''
        : formatJumlah(p.biayaTetapBulanan);
  }

  int get _biayaTetapIsian => parseRupiah(_biayaTetap.text) ?? 0;

  bool _berubah(Pengaturan p) =>
      _nama.text.trim() != p.namaUsaha ||
      _margin != p.targetMarginPersen ||
      _pembulatan != p.pembulatan ||
      _biayaTetapIsian != p.biayaTetapBulanan;

  Future<void> _simpan(Pengaturan p) async {
    if (_nama.text.trim().isEmpty) {
      tampilkanPesan(context, 'Nama usaha wajib diisi', galat: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _menyimpan = true);
    try {
      await ref
          .read(repoProvider)
          .simpanPengaturan(
            p.copyWith(
              namaUsaha: _nama.text.trim(),
              targetMarginPersen: _margin,
              pembulatan: _pembulatan,
              biayaTetapBulanan: _biayaTetapIsian,
            ),
          );
      ref.invalidate(pengaturanProvider);
      segarkanData(ref);
      if (mounted) tampilkanPesan(context, 'Pengaturan disimpan');
    } catch (e) {
      if (mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pengaturan = ref.watch(pengaturanProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: switch (pengaturan) {
        AsyncData(:final value) => _isi(context, value),
        AsyncError(:final error) => TampilanGalat(
          galat: error,
          onCoba: () => ref.invalidate(pengaturanProvider),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _isi(BuildContext context, Pengaturan p) {
    _isiDari(p);
    final tema = Theme.of(context);
    final abu = tema.textTheme.bodyMedium?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + ruangBawah(context)),
      children: [
        const BagianAkun(),
        const SizedBox(height: 8),
        TextField(
          controller: _nama,
          textCapitalization: TextCapitalization.words,
          inputFormatters: [batasHuruf(100)],
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Nama usaha'),
        ),
        const JudulBagian('Target untung kotor'),
        Row(
          children: [
            Expanded(
              child: Slider(
                value: _margin,
                min: 10,
                max: 70,
                divisions: 60,
                label: formatPersen(_margin),
                onChanged: (v) => setState(() => _margin = v),
              ),
            ),
            SizedBox(
              width: 56,
              child: Text(
                formatPersen(_margin),
                textAlign: TextAlign.end,
                style: tema.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        Text(
          'Dari setiap Rp100 penjualan, ${formatRupiah(_margin.round())} ingin '
          'jadi untung kotor. Dipakai untuk harga saran & status resep.',
          style: abu,
        ),
        const JudulBagian('Bulatkan harga jual ke atas'),
        SegmentedButton<int>(
          segments: [
            for (final n in const [100, 500, 1000])
              ButtonSegment(value: n, label: Text(formatRupiah(n))),
          ],
          selected: {_pembulatan},
          onSelectionChanged: (s) => setState(() => _pembulatan = s.first),
        ),
        const JudulBagian('Biaya tetap bulanan'),
        TextField(
          controller: _biayaTetap,
          keyboardType: TextInputType.number,
          inputFormatters: [RupiahInputFormatter()],
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Biaya tetap per bulan',
            prefixText: 'Rp ',
            hintText: '0',
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Sewa, gaji, listrik, dan biaya lain yang tetap keluar walau tidak '
          'ada penjualan. Dipakai untuk menghitung balik modal.',
          style: abu,
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _menyimpan || !_berubah(p) ? null : () => _simpan(p),
          child: Text(_menyimpan ? 'Menyimpan…' : 'Simpan pengaturan'),
        ),
        const _BagianChannel(),
        const JudulBagian('Data & server'),
        Text(
          'Backup menyimpan semua resep, bahan, channel, dan pengaturan ke '
          'satu berkas. Simpan di Google Drive atau kirim ke WhatsApp sendiri.',
          style: abu,
        ),
        const SizedBox(height: 8),
        const TombolCadangan(),
        const SizedBox(height: 8),
        const BarisAlamatServer(),
      ],
    );
  }
}

class _BagianChannel extends ConsumerWidget {
  const _BagianChannel();

  Future<void> _ubah(
    BuildContext context,
    WidgetRef ref, [
    Channel? lama,
  ]) async {
    final hasil = await showDialog<(String, double)>(
      context: context,
      builder: (_) => _DialogChannel(lama: lama),
    );
    if (hasil == null || !context.mounted) return;
    try {
      await ref.read(repoProvider).simpanChannel(lama?.id, hasil.$1, hasil.$2);
      ref.invalidate(daftarChannelProvider);
      segarkanData(ref);
      if (context.mounted) tampilkanPesan(context, '${hasil.$1} disimpan');
    } catch (e) {
      if (context.mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  Future<void> _hapus(BuildContext context, WidgetRef ref, Channel c) async {
    final ya = await konfirmasi(
      context,
      judul: 'Hapus ${c.nama}?',
      isi: 'Channel ini tidak akan muncul lagi di harga saran.',
      tombol: 'Hapus',
    );
    if (!ya || !context.mounted) return;
    try {
      await ref.read(repoProvider).hapusChannel(c.id);
      ref.invalidate(daftarChannelProvider);
      segarkanData(ref);
    } catch (e) {
      if (context.mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final channel = ref.watch(daftarChannelProvider);
    final tema = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JudulBagian(
          'Channel jual & komisi',
          aksi: TextButton.icon(
            onPressed: () => _ubah(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('Tambah'),
          ),
        ),
        Text(
          'Isi komisi sesuai yang dipotong aplikasi pesan-antar di akunmu. '
          'Harga saran tiap channel dihitung supaya untungmu tetap sesuai target.',
          style: tema.textTheme.bodyMedium?.copyWith(
            color: tema.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        switch (channel) {
          AsyncData(:final value) => Card(
            child: Column(
              children: [
                for (final (i, c) in value.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    title: Text(c.nama),
                    subtitle: Text(
                      c.bawaan
                          ? 'tanpa komisi'
                          : c.komisiPersen == 0
                          ? 'komisi belum diisi (0%)'
                          : 'komisi ${formatPersen(c.komisiPersen)}',
                    ),
                    trailing: c.bawaan
                        ? null
                        : IconButton(
                            tooltip: 'Hapus ${c.nama}',
                            onPressed: () => _hapus(context, ref, c),
                            icon: const Icon(Icons.delete_outline),
                          ),
                    onTap: c.bawaan ? null : () => _ubah(context, ref, c),
                  ),
                ],
              ],
            ),
          ),
          AsyncError(:final error) => TampilanGalat(
            galat: error,
            onCoba: () => ref.invalidate(daftarChannelProvider),
          ),
          _ => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        },
      ],
    );
  }
}

class _DialogChannel extends StatefulWidget {
  const _DialogChannel({this.lama});

  final Channel? lama;

  @override
  State<_DialogChannel> createState() => _DialogChannelState();
}

class _DialogChannelState extends State<_DialogChannel> {
  final _kunci = GlobalKey<FormState>();
  late final _nama = TextEditingController(text: widget.lama?.nama ?? '');
  late final _komisi = TextEditingController(
    text: widget.lama == null || widget.lama!.komisiPersen == 0
        ? ''
        : teksJumlah(widget.lama!.komisiPersen),
  );

  @override
  void dispose() {
    _nama.dispose();
    _komisi.dispose();
    super.dispose();
  }

  void _simpan() {
    if (!_kunci.currentState!.validate()) return;
    Navigator.pop(context, (
      _nama.text.trim(),
      parseJumlah(_komisi.text) ?? 0.0,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.lama == null ? 'Channel baru' : 'Ubah channel'),
      content: Form(
        key: _kunci,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nama,
              autofocus: widget.lama == null,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [batasHuruf(50)],
              decoration: const InputDecoration(
                labelText: 'Nama channel',
                hintText: 'mis. Titip di kantin',
              ),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Nama wajib diisi' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _komisi,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                jumlahInputFormatter,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: const InputDecoration(
                labelText: 'Komisi',
                suffixText: '%',
                helperText: 'Kosongkan jika tanpa komisi.',
              ),
              validator: (v) {
                if ((v ?? '').trim().isEmpty) return null;
                final n = parseJumlah(v!);
                if (n == null || n < 0 || n >= 100) {
                  return 'Isi angka 0 sampai di bawah 100';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        TextButton(onPressed: _simpan, child: const Text('Simpan')),
      ],
    );
  }
}
