import 'dart:async';

import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/desain.dart';
import '../../core/format_angka.dart';
import '../../core/input_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// Hitung balik modal / BEP (design/layar/09-balik-modal-bep.html).
/// Semua angka dihitung server; layar ini hanya mengirim isian.
class BalikModalPage extends ConsumerWidget {
  const BalikModalPage({super.key, this.resepId});

  /// Resep yang langsung dipilih (mis. dari detail resep).
  final int? resepId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pengaturan = ref.watch(pengaturanProvider);
    final resep = ref.watch(daftarResepProvider);
    final galat = pengaturan.error ?? resep.error;
    return Scaffold(
      backgroundColor: AppColors.page,
      body: PatternBackground(
        lingkaranAtas: TileWarna.ungu.latar,
        lingkaranBawah: AppColors.limeSoft,
        ikon: const [LucideIcons.target, LucideIcons.cookie],
        child: SafeArea(
          child: switch ((pengaturan.value, resep.value)) {
            _ when galat != null => TampilanGalat(
              galat: galat,
              onCoba: () {
                ref.invalidate(pengaturanProvider);
                ref.invalidate(daftarResepProvider);
              },
            ),
            (final Pengaturan p, final List<RingkasanResep> daftar) =>
              _IsiBalikModal(pengaturan: p, daftar: daftar, resepAwal: resepId),
            _ => const Center(
              child: CircularProgressIndicator(color: AppColors.ink),
            ),
          },
        ),
      ),
    );
  }
}

class _IsiBalikModal extends ConsumerStatefulWidget {
  const _IsiBalikModal({
    required this.pengaturan,
    required this.daftar,
    this.resepAwal,
  });

  final Pengaturan pengaturan;
  final List<RingkasanResep> daftar;
  final int? resepAwal;

  @override
  ConsumerState<_IsiBalikModal> createState() => _IsiBalikModalState();
}

class _IsiBalikModalState extends ConsumerState<_IsiBalikModal> {
  static const _hariDefault = 26;

  late final _biaya = TextEditingController(
    text: widget.pengaturan.biayaTetapBulanan == 0
        ? ''
        : formatJumlah(widget.pengaturan.biayaTetapBulanan),
  );
  late final _hari = TextEditingController(text: '$_hariDefault');
  late int _biayaTersimpan = widget.pengaturan.biayaTetapBulanan;
  late RingkasanResep? _resep = _resepAwal();

  /// Nilai yang sudah "dikunci" untuk dihitung (setelah jeda mengetik).
  late int _biayaHitung = widget.pengaturan.biayaTetapBulanan;
  int? _hariHitung = _hariDefault;
  Timer? _tunda;
  Bep? _terakhir;
  bool _menyimpan = false;

  RingkasanResep? _resepAwal() {
    final d = widget.daftar;
    return d.where((r) => r.id == widget.resepAwal).firstOrNull ??
        d.where((r) => r.hargaJual != null).firstOrNull ??
        d.firstOrNull;
  }

  @override
  void initState() {
    super.initState();
    _biaya.addListener(_berubah);
    _hari.addListener(_berubah);
  }

  @override
  void dispose() {
    _tunda?.cancel();
    _biaya.dispose();
    _hari.dispose();
    super.dispose();
  }

  void _berubah() {
    _tunda?.cancel();
    _tunda = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      final hari = int.tryParse(_hari.text.trim());
      setState(() {
        _biayaHitung = parseRupiah(_biaya.text) ?? 0;
        _hariHitung = (hari != null && hari >= 1 && hari <= 31) ? hari : null;
      });
    });
  }

  Future<void> _pilihResep() async {
    FocusScope.of(context).unfocus();
    final r = await showModalBottomSheet<RingkasanResep>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.page,
      builder: (_) => LembarPilih<RingkasanResep>(
        judul: 'Pilih resep',
        item: widget.daftar,
        nama: (r) => r.nama,
        subjudul: _subjudulResep,
        kategori: (r) => r.kategori,
      ),
    );
    if (r != null && mounted) setState(() => _resep = r);
  }

  Future<void> _simpanBiaya() async {
    final nilai = parseRupiah(_biaya.text) ?? 0;
    setState(() => _menyimpan = true);
    try {
      final repo = ref.read(repoProvider);
      final p = await repo.pengaturan();
      await repo.simpanPengaturan(p.copyWith(biayaTetapBulanan: nilai));
      ref.invalidate(pengaturanProvider);
      if (!mounted) return;
      setState(() {
        _biayaTersimpan = nilai;
        _menyimpan = false;
      });
      tampilkanPesan(context, 'Biaya tetap bulanan disimpan');
    } catch (e) {
      if (!mounted) return;
      setState(() => _menyimpan = false);
      tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final resep = _resep;
    final blok = <Widget>[
      const KepalaHalaman(judul: 'Balik modal'),
      if (resep == null)
        const _Info(
          'Belum ada resep. Buat resep dan isi harga jualnya dulu, lalu '
          'hitung kapan usahamu balik modal.',
          ikon: LucideIcons.bookOpen,
        )
      else ...[
        KartuPilih(
          ikon: ikonKategori(resep.kategori).$1,
          warna: ikonKategori(resep.kategori).$2,
          judul: resep.nama,
          subjudul: _subjudulResep(resep),
          onTap: _pilihResep,
        ),
        _isian(),
        _hasil(resep),
      ],
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        for (final (i, b) in blok.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 14),
            child: b,
          ),
      ],
    );
  }

  Widget _isian() {
    final biaya = parseRupiah(_biaya.text) ?? 0;
    final hariSalah = _hariHitung == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: KotakIsian(
                label: 'Biaya tetap / bulan',
                controller: _biaya,
                awalan: 'Rp',
                inputFormatters: [RupiahInputFormatter()],
                keterangan: 'Sewa, gaji, listrik',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: KotakIsian(
                label: 'Hari buka / bulan',
                controller: _hari,
                akhiran: 'hari',
                inputFormatters: [jumlahInputFormatter],
                keterangan: hariSalah ? 'Isi 1 sampai 31' : 'Hari jualan',
              ),
            ),
          ],
        ),
        if (biaya != _biayaTersimpan)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _menyimpan ? null : _simpanBiaya,
              style: TextButton.styleFrom(foregroundColor: AppColors.limeDeep),
              icon: const Icon(LucideIcons.save, size: 18),
              label: Text(
                'Simpan ${formatRupiah(biaya)} sebagai biaya tetap bulanan',
                style: gayaTeks(
                  size: 13,
                  weight: FontWeight.w700,
                  color: AppColors.limeDeep,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _hasil(RingkasanResep resep) {
    final hari = _hariHitung;
    if (hari == null) {
      return const _Info(
        'Hari buka per bulan harus 1 sampai 31.',
        ikon: LucideIcons.info,
      );
    }
    final hasil = ref.watch(bepProvider((resep.id, _biayaHitung, hari)));
    if (hasil case AsyncData(:final value)) _terakhir = value;
    final bep = (_terakhir?.resepId == resep.id) ? _terakhir : null;
    if (bep == null) {
      return switch (hasil) {
        AsyncError(:final error) => _Info(pesanGalat(error)),
        _ => const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator(color: AppColors.ink)),
        ),
      };
    }
    final satuan = bep.hasilSatuan;
    return switch (bep.status) {
      StatusBep.belumAdaHarga => _Info(
        '${bep.nama} belum punya harga jual. Isi harga jualnya dulu supaya '
        'target balik modal bisa dihitung.',
        tombol: 'Isi harga jual',
        onTombol: () => context.push('/resep/${bep.resepId}'),
      ),
      StatusBep.tidakBalikModal => _KartuTidakBalikModal(bep),
      StatusBep.balikModal when (bep.porsiPerBulan ?? 0) == 0 => const _Info(
        'Isi biaya tetap bulanan (sewa, gaji, listrik, dll.) untuk '
        'melihat berapa yang harus terjual supaya balik modal.',
        ikon: LucideIcons.wallet,
      ),
      StatusBep.balikModal => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _KartuTarget(bep),
          const SizedBox(height: 14),
          _Info(
            'Tiap $satuan menyumbang '
            '${formatRupiah(bep.kontribusiPerPorsi!)} untuk menutup biaya '
            'tetap. Mulai $satuan ke-${formatJumlah(bep.porsiPerBulan! + 1)}, '
            'semuanya jadi untung bersih.',
            ikon: LucideIcons.lightbulb,
            lime: true,
          ),
        ],
      ),
    };
  }
}

String _subjudulResep(RingkasanResep r) {
  final modal = r.hppPerPorsi == null
      ? 'HPP belum bisa dihitung'
      : 'modal ${formatRupiah(r.hppPerPorsi!)}';
  final jual = r.hargaJual == null
      ? 'Belum ada harga jual'
      : 'Jual ${formatRupiah(r.hargaJual!)}';
  return '$jual · $modal';
}

/// Kartu gelap: target jual per bulan, kotak hari buka, per hari & omzet.
class _KartuTarget extends StatelessWidget {
  const _KartuTarget(this.bep);

  final Bep bep;

  @override
  Widget build(BuildContext context) {
    final jeda = AppMotion.of(context, const Duration(milliseconds: 25));
    final durasi = AppMotion.of(context, AppMotion.fast);
    return Semantics(
      label:
          'Kamu perlu menjual minimal ${bep.porsiPerBulan} ${bep.hasilSatuan} '
          'per bulan, sekitar ${bep.porsiPerHari} per hari, supaya balik modal.',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Target jual minimal supaya balik modal',
              style: gayaTeks(size: 12, color: AppColors.onInkMuted),
            ),
            const SizedBox(height: 10),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 8,
              children: [
                AngkaBergulir(
                  nilai: bep.porsiPerBulan!.toDouble(),
                  format: (v) => formatJumlah(v.round()),
                  style: gayaJudul(
                    size: 64,
                    color: AppColors.lime,
                    height: 0.9,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '${bep.hasilSatuan} / bulan',
                    style: gayaTeks(
                      weight: FontWeight.w600,
                      color: const Color(0xFFD9DCD4),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, batas) {
                const kolom = 13;
                const celah = 4.0;
                final lebar = (batas.maxWidth - celah * (kolom - 1)) / kolom;
                return Wrap(
                  spacing: celah,
                  runSpacing: celah,
                  children: [
                    for (var i = 0; i < bep.hariBuka; i++)
                      Container(
                            width: lebar,
                            height: 14,
                            decoration: BoxDecoration(
                              color: AppColors.lime,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          )
                          .animate(
                            key: ValueKey('${bep.hariBuka}-$i'),
                            delay: jeda * i,
                          )
                          .fadeIn(duration: durasi)
                          .scaleXY(begin: 0.4, end: 1, duration: durasi),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            Text(
              '${bep.hariBuka} kotak = ${bep.hariBuka} hari buka',
              style: gayaTeks(size: 11, color: const Color(0xFF8C9089)),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _StatGelap(
                    'Per hari',
                    '± ${formatJumlah(bep.porsiPerHari!)} ${bep.hasilSatuan}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatGelap(
                    'Omzet minimal',
                    formatRupiah(bep.omzetPerBulan!),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatGelap extends StatelessWidget {
  const _StatGelap(this.label, this.nilai);

  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.inkSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: gayaTeks(size: 11, color: AppColors.onInkMuted)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              nilai,
              style: gayaTeks(
                size: 17,
                weight: FontWeight.w700,
                color: AppColors.card,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KartuTidakBalikModal extends StatelessWidget {
  const _KartuTidakBalikModal(this.bep);

  final Bep bep;

  @override
  Widget build(BuildContext context) {
    return Container(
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
              const Icon(
                LucideIcons.trendingDown,
                color: AppColors.rugiOnInk,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tidak akan balik modal di harga ini',
                  style: gayaJudul(size: 19, color: AppColors.rugiOnInk),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Harga jual ${formatRupiah(bep.hargaJual!)} belum menutup modal '
            '${formatRupiah(bep.hppPerPorsi)} per ${bep.hasilSatuan}. Setiap '
            'penjualan justru menambah rugi. Naikkan harga jualnya dulu.',
            style: gayaTeks(size: 13, color: AppColors.onInkMuted),
          ),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.lime,
              foregroundColor: AppColors.ink,
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: () => context.push('/resep/${bep.resepId}'),
            child: Text(
              'Atur harga jual',
              style: gayaTeks(weight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kotak keterangan dengan ikon, opsional tombol.
class _Info extends StatelessWidget {
  const _Info(
    this.teks, {
    this.ikon = LucideIcons.info,
    this.lime = false,
    this.tombol,
    this.onTombol,
  });

  final String teks;
  final IconData ikon;
  final bool lime;
  final String? tombol;
  final VoidCallback? onTombol;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: lime ? const Color(0xFFEEF9C9) : AppColors.card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: lime ? AppColors.lime : AppColors.neutralTile,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(ikon, size: 18, color: AppColors.ink),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  teks,
                  style: gayaTeks(
                    size: 13,
                    color: lime ? const Color(0xFF2E3D00) : AppColors.ink,
                  ).copyWith(height: 1.5),
                ),
              ),
            ],
          ),
          if (tombol != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onTombol,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.ink,
                side: const BorderSide(color: AppColors.ink, width: 2),
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(tombol!, style: gayaTeks(weight: FontWeight.w700)),
            ),
          ],
        ],
      ),
    );
  }
}
