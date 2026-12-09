import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format_angka.dart';
import '../../core/input_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// Bagian "Harga jual" & "Harga saran per channel" di detail resep.
///
/// Setiap kali harga jual diketik, server menghitung ulang margin, food cost, untung,
/// dan status (pratinjau, belum disimpan). Tombol simpan muncul jika harga berubah.
class BagianHarga extends ConsumerStatefulWidget {
  const BagianHarga({super.key, required this.resepId});

  final int resepId;

  @override
  ConsumerState<BagianHarga> createState() => _BagianHargaState();
}

class _BagianHargaState extends ConsumerState<BagianHarga>
    with AutomaticKeepAliveClientMixin {
  // Tetap hidup walau digulir keluar layar, supaya harga yang sedang diketik tidak hilang.
  @override
  bool get wantKeepAlive => true;

  final _harga = TextEditingController();
  Timer? _tunda;
  int _urutan = 0;
  bool _terisi = false;
  bool _menghitung = false;
  bool _menyimpan = false;

  /// Hasil pratinjau dari harga yang sedang diketik. null = pakai data tersimpan.
  HargaResep? _pratinjau;
  Object? _galatPratinjau;

  @override
  void dispose() {
    _tunda?.cancel();
    _harga.dispose();
    super.dispose();
  }

  void _isiDari(HargaResep h) {
    if (_terisi) return;
    _terisi = true;
    final tersimpan = h.hargaJualTersimpan;
    _harga.text = tersimpan == null ? '' : formatJumlah(tersimpan);
  }

  int? get _hargaDiketik => parseRupiah(_harga.text);

  void _berubah(String _) {
    _tunda?.cancel();
    setState(() {});
    _tunda = Timer(const Duration(milliseconds: 400), _hitung);
  }

  Future<void> _hitung() async {
    final harga = _hargaDiketik;
    final urutan = ++_urutan;
    if (harga == null || harga <= 0) {
      setState(() {
        _pratinjau = null;
        _galatPratinjau = null;
        _menghitung = false;
      });
      return;
    }
    setState(() => _menghitung = true);
    try {
      final h = await ref
          .read(repoProvider)
          .hargaResep(widget.resepId, hargaJual: harga);
      if (!mounted || urutan != _urutan) return;
      setState(() {
        _pratinjau = h;
        _galatPratinjau = null;
        _menghitung = false;
      });
    } catch (e) {
      if (!mounted || urutan != _urutan) return;
      setState(() {
        _galatPratinjau = e;
        _menghitung = false;
      });
    }
  }

  void _pakai(int harga) {
    _harga.text = formatJumlah(harga);
    _berubah(_harga.text);
  }

  Future<void> _simpan() async {
    FocusScope.of(context).unfocus();
    setState(() => _menyimpan = true);
    try {
      final h = await ref
          .read(repoProvider)
          .simpanHargaJual(widget.resepId, _hargaDiketik);
      segarkanData(ref);
      if (!mounted) return;
      setState(() {
        _pratinjau = null;
        _menyimpan = false;
      });
      tampilkanPesan(
        context,
        h.hargaJualTersimpan == null
            ? 'Harga jual dikosongkan'
            : 'Harga jual ${formatRupiah(h.hargaJualTersimpan!)} disimpan',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _menyimpan = false);
      tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tersimpan = ref.watch(hargaResepProvider(widget.resepId));
    return switch (tersimpan) {
      AsyncData(:final value) => _isi(context, value),
      AsyncError(:final error) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Text(
          'Harga saran belum bisa dihitung: ${pesanGalat(error)}',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
      _ => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
    };
  }

  Widget _isi(BuildContext context, HargaResep tersimpan) {
    _isiDari(tersimpan);
    final tema = Theme.of(context);
    final diketik = _hargaDiketik;
    final kosong = diketik == null || diketik <= 0;
    final h = kosong ? tersimpan : (_pratinjau ?? tersimpan);
    final berubah = diketik != tersimpan.hargaJualTersimpan;
    final satuan = tersimpan.hasilSatuan;
    final saranLangsung = tersimpan.channel
        .where((c) => c.bawaan && c.hargaSaran != null)
        .firstOrNull
        ?.hargaSaran;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JudulBagian('Harga jual', aksi: kosong ? null : ChipStatus(h.status)),
        TextField(
          controller: _harga,
          keyboardType: TextInputType.number,
          inputFormatters: [RupiahInputFormatter()],
          onChanged: _berubah,
          decoration: InputDecoration(
            labelText: 'Harga jual per $satuan (jual langsung)',
            prefixText: 'Rp ',
            suffixIcon: _menghitung
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
        ),
        const SizedBox(height: 12),
        if (_galatPratinjau != null && !kosong)
          Text(
            pesanGalat(_galatPratinjau!),
            style: TextStyle(color: tema.colorScheme.error),
          )
        else if (kosong)
          Text(
            saranLangsung == null
                ? 'Isi harga jual untuk melihat untung dan status resep ini.'
                : 'Isi harga jual untuk melihat untung dan status. '
                      'Harga saran untuk jual langsung: '
                      '${formatRupiah(saranLangsung)}.',
            style: tema.textTheme.bodyMedium,
          )
        else if (h.analisis != null) ...[
          _Ringkasan(h: h, analisis: h.analisis!),
          const SizedBox(height: 8),
          Text(
            _kalimatStatus(h, h.analisis!, saranLangsung),
            style: tema.textTheme.bodyMedium?.copyWith(
              color: warnaStatus(h.status, tema.colorScheme),
            ),
          ),
        ],
        if (berubah) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _menyimpan || _menghitung ? null : _simpan,
            icon: _menyimpan
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check),
            label: Text(kosong ? 'Kosongkan harga jual' : 'Simpan harga jual'),
          ),
        ],
        JudulBagian(
          'Harga saran per channel',
          aksi: TextButton(
            onPressed: () => context.go('/pengaturan'),
            child: const Text('Atur komisi'),
          ),
        ),
        Text(
          'Target untung ${formatPersen(tersimpan.targetMarginPersen)}, '
          'dibulatkan ke atas per ${formatRupiah(tersimpan.pembulatan)}. '
          'Untung sudah dipotong komisi.',
          style: tema.textTheme.bodySmall?.copyWith(
            color: tema.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              for (final (i, c) in tersimpan.channel.indexed) ...[
                if (i > 0) const Divider(height: 1),
                _BarisChannel(
                  c: c,
                  satuan: satuan,
                  onPakai: c.bawaan && c.hargaSaran != null
                      ? () => _pakai(c.hargaSaran!)
                      : null,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _kalimatStatus(HargaResep h, AnalisisHarga a, int? saran) {
    final target = formatPersen(h.targetMarginPersen);
    return switch (h.status) {
      StatusMargin.aman =>
        'Mantap! Untungmu ${formatPersen(a.marginAktualPersen)} dari harga jual, '
            'sudah memenuhi target $target.',
      StatusMargin.tipis =>
        'Masih untung, tapi di bawah target $target.'
            '${saran == null ? '' : ' Coba naikkan ke ${formatRupiah(saran)}.'}',
      StatusMargin.rugi =>
        'Harga ini di bawah HPP: kamu rugi '
            '${formatRupiah(-a.untungPerPorsi)} per ${h.hasilSatuan}.',
      StatusMargin.belumAdaHarga => '',
    };
  }
}

class _Ringkasan extends StatelessWidget {
  const _Ringkasan({required this.h, required this.analisis});

  final HargaResep h;
  final AnalisisHarga analisis;

  @override
  Widget build(BuildContext context) {
    final warna = warnaStatus(h.status, Theme.of(context).colorScheme);
    return Row(
      children: [
        Expanded(
          child: _Angka(
            label: 'Untung per ${h.hasilSatuan}',
            nilai: formatRupiah(analisis.untungPerPorsi),
            warna: warna,
          ),
        ),
        Expanded(
          child: _Angka(
            label: 'Margin',
            nilai: formatPersen(analisis.marginAktualPersen),
            warna: warna,
          ),
        ),
        Expanded(
          child: _Angka(
            label: 'Food cost',
            nilai: formatPersen(analisis.foodCostPersen),
          ),
        ),
      ],
    );
  }
}

class _Angka extends StatelessWidget {
  const _Angka({required this.label, required this.nilai, this.warna});

  final String label;
  final String nilai;
  final Color? warna;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: tema.textTheme.bodySmall?.copyWith(
            color: tema.colorScheme.onSurfaceVariant,
          ),
        ),
        FittedBox(
          child: Text(
            nilai,
            style: tema.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: warna,
            ),
          ),
        ),
      ],
    );
  }
}

class _BarisChannel extends StatelessWidget {
  const _BarisChannel({required this.c, required this.satuan, this.onPakai});

  final HargaChannel c;
  final String satuan;
  final VoidCallback? onPakai;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final abu = tema.textTheme.bodySmall?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.nama, style: tema.textTheme.bodyLarge),
                Text(
                  c.bawaan
                      ? 'tanpa komisi'
                      : 'komisi ${formatPersen(c.komisiPersen)}',
                  style: abu,
                ),
              ],
            ),
          ),
          if (c.hargaSaran == null)
            Expanded(
              child: Text(
                c.galat ?? 'Belum bisa dihitung',
                textAlign: TextAlign.end,
                style: tema.textTheme.bodySmall?.copyWith(
                  color: tema.colorScheme.error,
                ),
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatRupiah(c.hargaSaran!),
                  style: tema.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (c.untungPerPorsi != null)
                  Text(
                    'untung ${formatRupiah(c.untungPerPorsi!)}/$satuan',
                    style: abu,
                  ),
              ],
            ),
          SizedBox(
            width: 64,
            child: onPakai == null
                ? null
                : TextButton(onPressed: onPakai, child: const Text('Pakai')),
          ),
        ],
      ),
    );
  }
}
