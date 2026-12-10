import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/desain.dart';
import '../../core/format_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// Simulasi kenaikan/penurunan harga bahan (design/layar/10-simulasi.html).
/// Server menghitung di salinan data, jadi tidak ada yang berubah sampai
/// pengguna menekan "Pakai harga ini".
class SimulasiPage extends ConsumerWidget {
  const SimulasiPage({super.key, this.bahanId});

  final int? bahanId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bahan = ref.watch(daftarBahanProvider);
    return Scaffold(
      backgroundColor: AppColors.page,
      body: PatternBackground(
        lingkaranAtas: TileWarna.biru.latar,
        lingkaranBawah: TileWarna.ungu.latar,
        ikon: const [LucideIcons.egg, LucideIcons.wheat],
        child: SafeArea(
          child: switch (bahan) {
            AsyncData(:final value) => _IsiSimulasi(
              daftar: value,
              bahanAwal: bahanId,
            ),
            AsyncError(:final error) => TampilanGalat(
              galat: error,
              onCoba: () => ref.invalidate(daftarBahanProvider),
            ),
            _ => const Center(
              child: CircularProgressIndicator(color: AppColors.ink),
            ),
          },
        ),
      ),
    );
  }
}

class _IsiSimulasi extends ConsumerStatefulWidget {
  const _IsiSimulasi({required this.daftar, this.bahanAwal});

  final List<Bahan> daftar;
  final int? bahanAwal;

  @override
  ConsumerState<_IsiSimulasi> createState() => _IsiSimulasiState();
}

class _IsiSimulasiState extends ConsumerState<_IsiSimulasi> {
  static const _biru = Color(0xFF2F55D4);
  static const _preset = [10.0, 20.0, 30.0, 50.0];

  late Bahan? _bahan =
      widget.daftar.where((b) => b.id == widget.bahanAwal).firstOrNull ??
      widget.daftar.firstOrNull;
  double _persen = 20;
  double _persenHitung = 20;
  Timer? _tunda;
  Simulasi? _terakhir;
  bool _menyimpan = false;

  @override
  void dispose() {
    _tunda?.cancel();
    super.dispose();
  }

  void _ubahPersen(double v, {bool langsung = false}) {
    setState(() => _persen = v);
    _tunda?.cancel();
    if (langsung) {
      setState(() => _persenHitung = v);
      return;
    }
    _tunda = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _persenHitung = _persen);
    });
  }

  Future<void> _pilihBahan() async {
    final b = await showModalBottomSheet<Bahan>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.page,
      builder: (_) => LembarPilih<Bahan>(
        judul: 'Pilih bahan',
        item: widget.daftar,
        nama: (b) => b.nama,
        subjudul: (b) => 'Sekarang ${_hargaPer(b.hargaBeli, b)}',
        kategori: (b) => b.kategori,
      ),
    );
    if (b != null && mounted) setState(() => _bahan = b);
  }

  Future<void> _pakaiHarga(Bahan b, int hargaBaru) async {
    final ya = await konfirmasi(
      context,
      judul: 'Pakai harga baru?',
      isi:
          'Harga ${b.nama} diubah dari ${_hargaPer(b.hargaBeli, b)} jadi '
          '${_hargaPer(hargaBaru, b)}. Harga lama tetap tersimpan di riwayat.',
      tombol: 'Pakai harga ini',
    );
    if (!ya || !mounted) return;
    setState(() => _menyimpan = true);
    try {
      final hasil = await ref.read(repoProvider).updateHargaMassal({
        b.id: hargaBaru,
      });
      segarkanData(ref);
      if (!mounted) return;
      final berubah = hasil.resep.where((r) => r.statusBerubah).length;
      tampilkanPesan(
        context,
        'Harga ${b.nama} jadi ${formatRupiah(hargaBaru)}. '
        '${hasil.resep.length} resep dihitung ulang'
        '${berubah > 0 ? ', $berubah statusnya berubah' : ''}.',
      );
      Navigator.maybePop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _menyimpan = false);
      tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bahan = _bahan;
    final kepala = KepalaHalaman(
      judul: 'Simulasi harga',
      trailing: Semantics(
        label: 'Data aman: simulasi tidak mengubah data',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: TileWarna.biru.latar,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                LucideIcons.shieldCheck,
                size: 13,
                color: Color(0xFF1F3F9E),
              ),
              const SizedBox(width: 4),
              Text(
                'Data aman',
                style: gayaTeks(
                  size: 11,
                  weight: FontWeight.w700,
                  color: const Color(0xFF1F3F9E),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (bahan == null) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          kepala,
          const SizedBox(height: 16),
          _KotakPesan(
            'Belum ada bahan. Catat bahan dan harganya dulu, lalu coba '
            'simulasikan kalau harganya naik.',
          ),
        ],
      );
    }

    final hasil = ref.watch(simulasiProvider((bahan.id, _persenHitung)));
    if (hasil case AsyncData(:final value)) _terakhir = value;
    final sim = _terakhir?.bahan.id == bahan.id ? _terakhir : null;
    final siap = sim != null && sim.persen == _persen && !hasil.isLoading;
    final (ikon, warna) = ikonKategori(bahan.kategori);

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            children: [
              kepala,
              const SizedBox(height: 14),
              KartuPilih(
                ikon: ikon,
                warna: warna,
                judul: bahan.nama,
                subjudul: 'Sekarang ${_hargaPer(bahan.hargaBeli, bahan)}',
                onTap: _pilihBahan,
              ),
              const SizedBox(height: 14),
              _kartuPersen(bahan, sim),
              const SizedBox(height: 14),
              Row(
                children: [
                  for (final (i, p) in _preset.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: _tombolPreset(p)),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              if (hasil case AsyncError(:final error) when sim == null)
                _KotakPesan(pesanGalat(error))
              else if (sim == null)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.ink),
                  ),
                )
              else
                _DaftarDampak(sim),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: SizedBox(
            width: double.infinity,
            height: 58,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                backgroundColor: AppColors.card,
                foregroundColor: AppColors.ink,
                side: const BorderSide(color: AppColors.ink, width: 2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              onPressed: (!siap || _persen == 0 || _menyimpan)
                  ? null
                  : () => _pakaiHarga(bahan, sim.hargaBaru),
              icon: const Icon(LucideIcons.check),
              label: Text(
                'Pakai harga ini sebagai harga baru',
                style: gayaTeks(weight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _kartuPersen(Bahan bahan, Simulasi? sim) {
    final arah = _persen > 0
        ? 'Kalau harganya naik'
        : _persen < 0
        ? 'Kalau harganya turun'
        : 'Harganya tetap';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      arah,
                      style: gayaTeks(size: 12, color: AppColors.muted),
                    ),
                    Text(
                      _teksPersen(_persen),
                      style: gayaJudul(size: 54, color: _biru, height: 1),
                    ),
                  ],
                ),
              ),
              if (sim != null && _persen != 0)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatRupiah(bahan.hargaBeli),
                      style: gayaTeks(
                        size: 12,
                        color: AppColors.muted,
                      ).copyWith(decoration: TextDecoration.lineThrough),
                    ),
                    Text(
                      formatRupiah(sim.hargaBaru),
                      style: gayaTeks(size: 18, weight: FontWeight.w700),
                    ),
                  ],
                ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: _biru,
              inactiveTrackColor: TileWarna.biru.latar,
              thumbColor: _biru,
              overlayColor: _biru.withValues(alpha: 0.12),
            ),
            child: Slider(
              value: _persen,
              min: -50,
              max: 100,
              divisions: 30,
              label: _teksPersen(_persen),
              semanticFormatterCallback: (v) =>
                  'Perubahan harga ${_teksPersen(v)}',
              onChanged: _ubahPersen,
              onChangeEnd: (v) => _ubahPersen(v, langsung: true),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final t in ['−50%', '0', '+50%', '+100%'])
                Text(t, style: gayaTeks(size: 11, color: AppColors.muted)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tombolPreset(double p) {
    final aktif = _persen == p;
    return Tekan(
      label: 'Naik ${p.round()} persen',
      onTap: () => _ubahPersen(p, langsung: true),
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.fast),
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: aktif ? _biru : AppColors.card,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          '+${p.round()}%',
          style: gayaTeks(
            size: 13,
            weight: aktif ? FontWeight.w700 : FontWeight.w600,
            color: aktif ? AppColors.card : AppColors.ink,
          ),
        ),
      ),
    );
  }
}

/// 20 → "+20%", -10 → "−10%", 0 → "0%".
String _teksPersen(double v) {
  final n = v.round();
  return n > 0 ? '+$n%' : (n < 0 ? '−${-n}%' : '0%');
}

/// "Rp2.000 / butir" atau "Rp9.000 / 500 g".
String _hargaPer(int harga, Bahan b) {
  final isi = b.jumlahBeli == 1
      ? b.satuanBeli
      : '${formatJumlah(b.jumlahBeli)} ${b.satuanBeli}';
  return '${formatRupiah(harga)} / $isi';
}

class _DaftarDampak extends StatelessWidget {
  const _DaftarDampak(this.sim);

  final Simulasi sim;

  @override
  Widget build(BuildContext context) {
    if (sim.resep.isEmpty) {
      return _KotakPesan(
        '${sim.bahan.nama} belum dipakai di resep mana pun, jadi tidak ada '
        'resep yang terdampak.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            '${sim.resep.length} resep ikut terdampak',
            style: gayaJudul(size: 17),
          ),
        ),
        const SizedBox(height: 8),
        for (final r in sim.resep)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _BarisDampak(r),
          ),
      ],
    );
  }
}

class _BarisDampak extends StatelessWidget {
  const _BarisDampak(this.r);

  final DampakResep r;

  @override
  Widget build(BuildContext context) {
    final (ikon, warna) = ikonKategori(r.kategori);
    final margin = (r.marginLama == null || r.marginBaru == null)
        ? null
        : '${formatPersen(r.marginLama!)} → ${formatPersen(r.marginBaru!)}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          IconTile(ikon: ikon, warna: warna, ukuran: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gayaTeks(size: 14, weight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    text: 'HPP ${formatRupiah(r.hppLama)} → ',
                    children: [
                      TextSpan(
                        text: formatRupiah(r.hppBaru),
                        style: gayaTeks(
                          size: 12,
                          weight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                  style: gayaTeks(size: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (margin != null)
                Text(margin, style: gayaTeks(size: 12, color: AppColors.muted)),
              const SizedBox(height: 3),
              AnimatedSwitcher(
                duration: AppMotion.of(context, AppMotion.fast),
                transitionBuilder: (anak, anim) => ScaleTransition(
                  scale: anim,
                  child: FadeTransition(opacity: anim, child: anak),
                ),
                child: StatusChip(r.statusBaru, key: ValueKey(r.statusBaru)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KotakPesan extends StatelessWidget {
  const _KotakPesan(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(teks, style: gayaTeks(size: 13, color: AppColors.muted)),
    );
  }
}
