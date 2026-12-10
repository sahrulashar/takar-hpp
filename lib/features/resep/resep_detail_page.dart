import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../core/desain.dart';
import '../../core/format_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';
import '../akun/pro_page.dart';
import 'teks_bagikan.dart';

/// Warna 3 komponen biaya terbesar + "Lainnya" (design/layar/04-detail-resep.html).
const _warnaBatang = [
  Color(0xFFF97316),
  Color(0xFF6D3FD1),
  Color(0xFF2F55D4),
  Color(0xFFC9CCC4),
];
const _warnaTile = [
  TileWarna.oranye,
  TileWarna.ungu,
  TileWarna.biru,
  TileWarna.netral,
];

/// Detail resep (design/layar/04-detail-resep.html): modal per porsi, untung,
/// balik modal, ke mana modalnya, harga jual saran per channel, bagikan.
class ResepDetailPage extends ConsumerStatefulWidget {
  const ResepDetailPage({super.key, required this.id});

  final int id;

  @override
  ConsumerState<ResepDetailPage> createState() => _ResepDetailPageState();
}

class _ResepDetailPageState extends ConsumerState<ResepDetailPage> {
  int get id => widget.id;

  Future<void> _hapus(Resep r) async {
    final ya = await konfirmasi(
      context,
      judul: 'Hapus ${r.nama}?',
      isi: 'Resep ini akan dihapus permanen.',
      tombol: 'Hapus',
    );
    if (!ya || !mounted) return;
    try {
      await ref.read(repoProvider).hapusResep(r.id);
      segarkanData(ref);
      if (!mounted) return;
      tampilkanPesan(context, '${r.nama} dihapus');
      context.pop();
    } catch (e) {
      if (mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  Future<void> _bagikan() async {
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
      if (mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  Future<void> _pakaiHarga(HargaResep h, int harga) async {
    final ya = await konfirmasi(
      context,
      judul: 'Pakai ${formatRupiah(harga)}?',
      isi:
          'Harga jual ${h.nama} per ${h.hasilSatuan} akan diganti menjadi '
          '${formatRupiah(harga)}.',
      tombol: 'Pakai',
    );
    if (!ya || !mounted) return;
    try {
      await ref.read(repoProvider).simpanHargaJual(id, harga);
      segarkanData(ref);
      if (mounted) {
        tampilkanPesan(context, 'Harga jual ${formatRupiah(harga)} disimpan');
      }
    } catch (e) {
      if (mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  void _menu(Resep r) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.page,
      showDragHandle: true,
      builder: (lembar) {
        Widget baris(
          IconData ikon,
          String teks,
          VoidCallback aksi, {
          TileWarna warna = TileWarna.netral,
          Widget? akhir,
        }) {
          return ListTile(
            leading: IconTile(ikon: ikon, warna: warna, ukuran: 40),
            title: Text(teks, style: gayaTeks(weight: FontWeight.w600)),
            trailing: akhir,
            onTap: () {
              Navigator.pop(lembar);
              aksi();
            },
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                baris(
                  LucideIcons.fileText,
                  'Ekspor PDF',
                  () => eksporPdf(context, ref, id, r.nama),
                  warna: TileWarna.biru,
                  akhir: ref.read(isProProvider)
                      ? null
                      : Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.ink,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'PRO',
                            style: gayaTeks(
                              size: 11,
                              weight: FontWeight.w700,
                              color: AppColors.lime,
                            ),
                          ),
                        ),
                ),
                baris(
                  LucideIcons.target,
                  'Hitung balik modal',
                  () => context.push('/balik-modal?resep=$id'),
                  warna: TileWarna.ungu,
                ),
                baris(
                  LucideIcons.trash2,
                  'Hapus resep',
                  () => _hapus(r),
                  warna: TileWarna.merah,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _segarkan() async {
    ref.invalidate(resepProvider(id));
    ref.invalidate(hppResepProvider(id));
    ref.invalidate(hargaResepProvider(id));
    ref.invalidate(bepResepProvider(id));
    try {
      await ref.read(hppResepProvider(id).future);
    } catch (_) {
      // Pesan galat sudah tampil di layar.
    }
  }

  @override
  Widget build(BuildContext context) {
    final resep = ref.watch(resepProvider(id));
    final r = resep.value;
    final bawah = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: AppColors.page,
      body: PatternBackground(
        lingkaranAtas: const Color(0xFFFFE7D6),
        lingkaranBawah: const Color(0xFFECE3FF),
        ikon: const [LucideIcons.sprout],
        child: SafeArea(
          bottom: false,
          child: switch (resep) {
            AsyncError(:final error) when r == null => Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: KepalaHalaman(judul: 'Detail resep'),
                ),
                Expanded(
                  child: TampilanGalat(
                    galat: error,
                    onCoba: () => ref.invalidate(resepProvider(id)),
                  ),
                ),
              ],
            ),
            _ when r == null => const Center(
              child: CircularProgressIndicator(color: AppColors.ink),
            ),
            _ => Stack(
              children: [
                RefreshIndicator(
                  color: AppColors.ink,
                  backgroundColor: AppColors.lime,
                  onRefresh: _segarkan,
                  child: _Isi(
                    r: r,
                    padding: EdgeInsets.fromLTRB(20, 20, 20, 104 + bawah),
                    onMenu: () => _menu(r),
                    onPakaiHarga: _pakaiHarga,
                  ),
                ),
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 16 + bawah,
                  child: _TombolBagikan(
                    onTap: ref.watch(hargaResepProvider(id)).hasValue
                        ? _bagikan
                        : null,
                  ),
                ),
              ],
            ),
          },
        ),
      ),
    );
  }
}

class _Isi extends ConsumerWidget {
  const _Isi({
    required this.r,
    required this.padding,
    required this.onMenu,
    required this.onPakaiHarga,
  });

  final Resep r;
  final EdgeInsets padding;
  final VoidCallback onMenu;
  final void Function(HargaResep, int) onPakaiHarga;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hpp = ref.watch(hppResepProvider(r.id));
    final harga = ref.watch(hargaResepProvider(r.id));
    final bep = ref.watch(bepResepProvider(r.id));
    final (ikon, warna) = ikonKategori(r.kategori);

    final blok = <Widget>[
      KepalaHalaman(
        judul: 'Detail resep',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TombolPutih(
              ikon: LucideIcons.ellipsis,
              label: 'Menu lainnya',
              onTap: onMenu,
            ),
            const SizedBox(width: 8),
            _TombolPutih(
              ikon: LucideIcons.pencil,
              label: 'Ubah resep',
              onTap: () => context.push('/resep/${r.id}/ubah'),
            ),
          ],
        ),
      ),
      Row(
        children: [
          IconTile(ikon: ikon, warna: warna, ukuran: 60),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.nama,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: gayaJudul(size: 28, height: 1.05),
                ),
                const SizedBox(height: 4),
                Text(
                  '${r.kategori} · ${formatJumlah(r.hasilJumlah)} '
                  '${r.hasilSatuan} per adonan',
                  style: gayaTeks(size: 13, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
      switch (hpp) {
        AsyncError(:final error) => _KartuGalat(pesanGalat(error)),
        AsyncData(:final value) => _KartuModal(
          r: r,
          hpp: value,
          harga: harga.value,
          bep: bep.value,
        ),
        _ => const _Memuat(tinggi: 190),
      },
      if (hpp case AsyncData(:final value)) _KeManaModalnya(r: r, h: value),
      switch (harga) {
        AsyncData(:final value) => _HargaSaran(
          h: value,
          onPakai: (n) => onPakaiHarga(value, n),
        ),
        AsyncError(:final error) => Text(
          'Harga saran belum bisa dihitung: ${pesanGalat(error)}',
          style: gayaTeks(size: 13, color: const Color(0xFFB42318)),
        ),
        _ => const _Memuat(tinggi: 140),
      },
    ];

    final jeda = AppMotion.of(context, const Duration(milliseconds: 40));
    final durasi = AppMotion.of(context, AppMotion.base);
    // Column (bukan ListView): animasi masuk tiap blok hanya diputar sekali,
    // tidak terulang setiap kali blok keluar-masuk layar saat di-scroll.
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, b) in blok.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 16),
              child: b
                  .animate(delay: jeda * i)
                  .fadeIn(duration: durasi)
                  .slideY(
                    begin: 0.04,
                    end: 0,
                    duration: durasi,
                    curve: AppMotion.baseCurve,
                  ),
            ),
        ],
      ),
    );
  }
}

class _TombolPutih extends StatelessWidget {
  const _TombolPutih({
    required this.ikon,
    required this.label,
    required this.onTap,
  });

  final IconData ikon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tekan(
    label: label,
    onTap: onTap,
    child: Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(ikon, size: 20, color: AppColors.ink),
    ),
  );
}

/// Kartu lime: modal per porsi, chip status, untung & balik modal.
class _KartuModal extends StatelessWidget {
  const _KartuModal({
    required this.r,
    required this.hpp,
    required this.harga,
    required this.bep,
  });

  final Resep r;
  final RincianHpp hpp;
  final HargaResep? harga;
  final Bep? bep;

  @override
  Widget build(BuildContext context) {
    final analisis = harga?.analisis;
    final satuan = r.hasilSatuan;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(
        color: AppColors.lime,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Modal per $satuan',
                      style: gayaTeks(
                        size: 12,
                        weight: FontWeight.w600,
                        color: AppColors.limeDeep,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: AngkaBergulir(
                        nilai: hpp.hppPerPorsi.toDouble(),
                        format: (v) => formatRupiah(v.round()),
                        style: gayaJudul(size: 40, height: 1),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (harga != null) _ChipGelap(harga!),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _Ubin(
                  label: 'Untung / $satuan',
                  nilai: analisis == null
                      ? '—'
                      : formatRupiah(analisis.untungPerPorsi),
                  catatan: analisis == null ? 'Isi harga jual dulu' : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Tekan(
                  label: 'Hitung balik modal',
                  onTap: () => context.push('/balik-modal?resep=${r.id}'),
                  child: _Ubin(
                    label: 'Balik modal',
                    nilai: _teksBalikModal(bep),
                    catatan: _catatanBalikModal(bep),
                    panah: true,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _teksBalikModal(Bep? b) {
    if (b == null) return '…';
    return switch (b.status) {
      StatusBep.balikModal when b.biayaTetapBulanan == 0 => '—',
      StatusBep.balikModal => '${formatJumlah(b.porsiPerBulan ?? 0)} / bulan',
      StatusBep.tidakBalikModal => 'Tidak balik',
      StatusBep.belumAdaHarga => '—',
    };
  }

  static String? _catatanBalikModal(Bep? b) => switch (b?.status) {
    StatusBep.balikModal when b!.biayaTetapBulanan == 0 =>
      'Isi biaya tetap dulu',
    StatusBep.belumAdaHarga => 'Isi harga jual dulu',
    StatusBep.tidakBalikModal => 'Harga di bawah modal',
    _ => null,
  };
}

/// Chip status di atas kartu lime: latar gelap, teks berwarna status.
class _ChipGelap extends StatelessWidget {
  const _ChipGelap(this.h);

  final HargaResep h;

  @override
  Widget build(BuildContext context) {
    final (warna, ikon) = switch (h.status) {
      StatusMargin.aman => (AppColors.lime, LucideIcons.check),
      StatusMargin.tipis => (AppColors.tipisOnInk, LucideIcons.triangleAlert),
      StatusMargin.rugi => (AppColors.rugiOnInk, LucideIcons.trendingDown),
      StatusMargin.belumAdaHarga => (AppColors.onInkMuted, LucideIcons.minus),
    };
    final margin = h.analisis?.marginAktualPersen;
    final teks = margin == null
        ? h.status.label
        : '${h.status.label} ${persenBulat(margin)}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikon, size: 14, color: warna),
          const SizedBox(width: 5),
          Text(
            teks,
            style: gayaTeks(size: 12, weight: FontWeight.w700, color: warna),
          ),
        ],
      ),
    );
  }
}

class _Ubin extends StatelessWidget {
  const _Ubin({
    required this.label,
    required this.nilai,
    this.catatan,
    this.panah = false,
  });

  final String label;
  final String nilai;
  final String? catatan;
  final bool panah;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: AppColors.limeSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gayaTeks(
                    size: 11,
                    weight: FontWeight.w600,
                    color: AppColors.limeDeep,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    nilai,
                    style: gayaTeks(size: 17, weight: FontWeight.w700),
                  ),
                ),
                if (catatan != null)
                  Text(
                    catatan!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: gayaTeks(size: 11, color: AppColors.limeDeep),
                  ),
              ],
            ),
          ),
          if (panah)
            const Icon(
              LucideIcons.chevronRight,
              size: 16,
              color: AppColors.limeDeep,
            ),
        ],
      ),
    );
  }
}

/// Satu potong batang "Ke mana modalnya?": 3 terbesar + sisanya jadi "Lainnya".
typedef _Potong = ({String nama, int perPorsi, double persen, IconData ikon});

/// Kartu putih: batang komposisi modal per porsi, legenda, dan rincian lengkap.
class _KeManaModalnya extends ConsumerStatefulWidget {
  const _KeManaModalnya({required this.r, required this.h});

  final Resep r;
  final RincianHpp h;

  @override
  ConsumerState<_KeManaModalnya> createState() => _KeManaModalnyaState();
}

class _KeManaModalnyaState extends ConsumerState<_KeManaModalnya> {
  bool _buka = false;

  IconData _ikon(KomponenBiaya k, Map<String, String> kategoriBahan) =>
      switch (k.jenis) {
        JenisKomponen.subResep => LucideIcons.bookOpen,
        JenisKomponen.biayaPerBatch ||
        JenisKomponen.biayaPerPorsi => LucideIcons.receipt,
        JenisKomponen.bahan => switch (kategoriBahan[k.nama]) {
          final String kat => ikonKategori(kat).$1,
          null => LucideIcons.box,
        },
      };

  List<_Potong> _potong(Map<String, String> kategoriBahan) {
    final urut = [...widget.h.komponen]
      ..sort((a, b) => b.perPorsi.compareTo(a.perPorsi));
    _Potong dari(KomponenBiaya k) => (
      nama: k.nama,
      perPorsi: k.perPorsi,
      persen: k.persenHpp,
      ikon: _ikon(k, kategoriBahan),
    );
    if (urut.length <= 4) return [for (final k in urut) dari(k)];
    final sisa = urut.skip(3);
    return [
      for (final k in urut.take(3)) dari(k),
      (
        nama: 'Lainnya',
        perPorsi: sisa.fold(0, (n, k) => n + k.perPorsi),
        persen: sisa.fold(0.0, (n, k) => n + k.persenHpp),
        ikon: LucideIcons.ellipsis,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final h = widget.h;
    final kategoriBahan = {
      for (final b in ref.watch(daftarBahanProvider).value ?? const <Bahan>[])
        b.nama: b.kategori,
    };
    final potong = _potong(kategoriBahan);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Ke mana modalnya?', style: gayaJudul(size: 17)),
          const SizedBox(height: 12),
          if (potong.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Belum ada biaya. Tambahkan bahan ke resep ini.',
                style: gayaTeks(size: 13, color: AppColors.muted),
              ),
            )
          else ...[
            ExcludeSemantics(
              child: SizedBox(
                height: 12,
                child: Row(
                  children: [
                    for (final (i, p) in potong.indexed) ...[
                      if (i > 0) const SizedBox(width: 3),
                      Expanded(
                        flex: (p.persen * 10).round().clamp(1, 1000),
                        child: Container(
                          decoration: BoxDecoration(
                            color: _warnaBatang[i % _warnaBatang.length],
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, batas) {
                final lebar = (batas.maxWidth - 12) / 2;
                return Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    for (final (i, p) in potong.indexed)
                      SizedBox(
                        width: lebar,
                        child: _Legenda(
                          p: p,
                          warna: _warnaTile[i % _warnaTile.length],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
          const SizedBox(height: 4),
          Tekan(
            label: _buka ? 'Tutup rincian' : 'Lihat rincian lengkap',
            onTap: () => setState(() => _buka = !_buka),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _buka ? 'Tutup rincian' : 'Lihat rincian lengkap',
                    style: gayaTeks(
                      size: 13,
                      weight: FontWeight.w700,
                      color: AppColors.limeDeep,
                    ),
                  ),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: _buka ? 0.5 : 0,
                    duration: AppMotion.of(context, AppMotion.fast),
                    child: const Icon(
                      LucideIcons.chevronDown,
                      size: 16,
                      color: AppColors.limeDeep,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: AppMotion.of(context, AppMotion.base),
            curve: AppMotion.baseCurve,
            alignment: Alignment.topCenter,
            child: _buka
                ? _Rincian(r: r, h: h, ikon: (k) => _ikon(k, kategoriBahan))
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _Legenda extends StatelessWidget {
  const _Legenda({required this.p, required this.warna});

  final _Potong p;
  final TileWarna warna;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${p.nama}, ${formatRupiah(p.perPorsi)}, ${persenBulat(p.persen)}',
      excludeSemantics: true,
      child: Row(
        children: [
          IconTile(ikon: p.ikon, warna: warna, ukuran: 30),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gayaTeks(size: 13, weight: FontWeight.w600),
                ),
                Text(
                  formatRupiah(p.perPorsi),
                  style: gayaTeks(size: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Semua komponen + total + isi resep, dibuka dari "Lihat rincian lengkap".
class _Rincian extends StatelessWidget {
  const _Rincian({required this.r, required this.h, required this.ikon});

  final Resep r;
  final RincianHpp h;
  final IconData Function(KomponenBiaya) ikon;

  @override
  Widget build(BuildContext context) {
    final satuan = r.hasilSatuan;
    final abu = gayaTeks(size: 12, color: AppColors.muted);
    Widget total(String label, int nilai, {bool tebal = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: gayaTeks(
                size: 13,
                weight: tebal ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          Text(
            formatRupiah(nilai),
            style: gayaTeks(
              size: 13,
              weight: tebal ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 1, color: AppColors.neutralTile),
          const SizedBox(height: 10),
          for (final k in h.komponen)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  IconTile(ikon: ikon(k), warna: TileWarna.netral, ukuran: 30),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          k.nama,
                          style: gayaTeks(size: 13, weight: FontWeight.w600),
                        ),
                        Text(
                          '${switch (k.jenis) {
                            JenisKomponen.bahan => '',
                            JenisKomponen.subResep => 'sub-resep · ',
                            JenisKomponen.biayaPerBatch => 'biaya per adonan · ',
                            JenisKomponen.biayaPerPorsi => 'biaya per $satuan · ',
                          }}${formatPersen(k.persenHpp)} dari modal',
                          style: abu,
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatRupiah(k.perPorsi),
                        style: gayaTeks(size: 13, weight: FontWeight.w700),
                      ),
                      if (k.jenis != JenisKomponen.biayaPerPorsi)
                        Text('${formatRupiah(k.biaya)}/adonan', style: abu),
                    ],
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          const Divider(height: 1, color: AppColors.neutralTile),
          const SizedBox(height: 6),
          total('Total bahan per adonan', h.totalBahan),
          if (h.biayaPerBatch > 0)
            total('Biaya lain per adonan', h.biayaPerBatch),
          total('Modal sekali masak', h.hppBatch, tebal: true),
          if (h.biayaPerPorsi > 0)
            total('Biaya lain per $satuan', h.biayaPerPorsi),
          total('Modal per $satuan', h.hppPerPorsi, tebal: true),
          const SizedBox(height: 12),
          Text('Isi resep', style: gayaJudul(size: 15)),
          const SizedBox(height: 4),
          if (r.item.isEmpty)
            Text('Belum ada bahan.', style: abu)
          else
            for (final i in r.item)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Icon(
                      i.subResepId != null
                          ? LucideIcons.bookOpen
                          : LucideIcons.dot,
                      size: 16,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(child: Text(i.nama, style: gayaTeks(size: 13))),
                    Text(
                      '${formatJumlah(i.jumlah)} ${i.satuan}',
                      style: gayaTeks(size: 13, weight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// "Harga jual disarankan": satu kartu putih per channel.
class _HargaSaran extends StatelessWidget {
  const _HargaSaran({required this.h, required this.onPakai});

  final HargaResep h;
  final void Function(int) onPakai;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Harga jual disarankan', style: gayaJudul(size: 17)),
        const SizedBox(height: 4),
        Text(
          'Target untung ${formatPersen(h.targetMarginPersen)}, sudah dipotong '
          'komisi.',
          style: gayaTeks(size: 12, color: AppColors.muted),
        ),
        const SizedBox(height: 8),
        for (final c in h.channel) ...[
          _BarisChannel(
            c: c,
            h: h,
            onPakai:
                c.bawaan &&
                    c.hargaSaran != null &&
                    c.hargaSaran != h.hargaJualTersimpan
                ? () => onPakai(c.hargaSaran!)
                : null,
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _BarisChannel extends StatelessWidget {
  const _BarisChannel({required this.c, required this.h, this.onPakai});

  final HargaChannel c;
  final HargaResep h;
  final VoidCallback? onPakai;

  @override
  Widget build(BuildContext context) {
    final tersimpan = h.hargaJualTersimpan;
    final keterangan = c.bawaan
        ? switch (tersimpan) {
            null when onPakai != null => 'Ketuk untuk dipakai',
            final int n when onPakai != null =>
              'Harga jualmu ${formatRupiah(n)}',
            _ => null,
          }
        : 'Komisi ${formatPersen(c.komisiPersen)}';
    final kartu = Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          IconTile(
            ikon: c.bawaan ? LucideIcons.store : LucideIcons.bike,
            warna: c.bawaan ? TileWarna.lime : TileWarna.biru,
            ukuran: 36,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.nama,
                  style: gayaTeks(size: 14, weight: FontWeight.w600),
                ),
                if (keterangan != null)
                  Text(
                    keterangan,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: gayaTeks(size: 12, color: AppColors.muted),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (c.hargaSaran == null)
            Flexible(
              child: Text(
                c.galat ?? 'Belum bisa dihitung',
                textAlign: TextAlign.end,
                style: gayaTeks(size: 12, color: const Color(0xFFB42318)),
              ),
            )
          else
            Text(
              formatRupiah(c.hargaSaran!),
              style: gayaTeks(size: 16, weight: FontWeight.w700),
            ),
        ],
      ),
    );
    if (onPakai == null) return kartu;
    return Tekan(
      label: 'Pakai ${formatRupiah(c.hargaSaran!)} sebagai harga jual',
      onTap: onPakai,
      child: kartu,
    );
  }
}

class _TombolBagikan extends StatelessWidget {
  const _TombolBagikan({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: 'Bagikan ke WhatsApp',
      excludeSemantics: true,
      child: Tekan(
        onTap: onTap,
        child: AnimatedOpacity(
          opacity: onTap == null ? 0.6 : 1,
          duration: AppMotion.of(context, AppMotion.fast),
          child: Container(
            height: 58,
            decoration: BoxDecoration(
              color: AppColors.ink,
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33121412),
                  blurRadius: 20,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  LucideIcons.messageCircle,
                  size: 20,
                  color: AppColors.lime,
                ),
                const SizedBox(width: 10),
                Text(
                  'Bagikan ke WhatsApp',
                  style: gayaTeks(
                    size: 16,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: TileWarna.merah.latar,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.circleAlert, color: TileWarna.merah.ikon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Modal belum bisa dihitung',
                  style: gayaTeks(
                    weight: FontWeight.w700,
                    color: TileWarna.merah.ikon,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  pesan,
                  style: gayaTeks(size: 13, color: TileWarna.merah.ikon),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Memuat extends StatelessWidget {
  const _Memuat({required this.tinggi});

  final double tinggi;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: tinggi,
    child: const Center(child: CircularProgressIndicator(color: AppColors.ink)),
  );
}
