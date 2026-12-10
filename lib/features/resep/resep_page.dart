import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/desain.dart';
import '../../core/format_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// Daftar resep (design/layar/03): jumlah aman/tipis/rugi, filter kategori,
/// modal per porsi, harga jual, dan status margin.
class ResepPage extends ConsumerStatefulWidget {
  const ResepPage({super.key});

  @override
  ConsumerState<ResepPage> createState() => _ResepPageState();
}

class _ResepPageState extends ConsumerState<ResepPage> {
  String? _kategori;

  @override
  Widget build(BuildContext context) {
    final resep = ref.watch(daftarResepProvider);
    return Scaffold(
      backgroundColor: AppColors.page,
      body: PatternBackground(
        lingkaranAtas: TileWarna.oranye.latar,
        lingkaranBawah: TileWarna.lime.latar,
        ikon: const [LucideIcons.chefHat, LucideIcons.cookie],
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: _Kepala(onTambah: () => context.push('/resep/baru')),
              ),
              Expanded(
                child: switch (resep) {
                  AsyncData(:final value) when value.isEmpty => ListView(
                    children: [
                      KeadaanKosong(
                        ikon: LucideIcons.bookOpen,
                        pesan:
                            'Belum ada resep. Masukkan bahan-bahanmu dulu di '
                            'tab Bahan, lalu susun resep pertamamu di sini.',
                        aksi: FilledButton.icon(
                          onPressed: () => context.push('/resep/baru'),
                          icon: const Icon(LucideIcons.plus),
                          label: const Text('Buat resep pertama'),
                        ),
                      ),
                    ],
                  ),
                  AsyncData(:final value) => _daftar(context, value),
                  AsyncError(:final error) => TampilanGalat(
                    galat: error,
                    onCoba: () => ref.invalidate(daftarResepProvider),
                  ),
                  _ => const Center(
                    child: CircularProgressIndicator(color: AppColors.ink),
                  ),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _daftar(BuildContext context, List<RingkasanResep> semua) {
    // Kategori diambil dari resep yang ada, urut sesuai kemunculan pertama.
    final kategori = <String>{for (final r in semua) r.kategori}.toList();
    final pilihan = kategori.contains(_kategori) ? _kategori : null;
    final tampil = [
      for (final r in semua)
        if (pilihan == null || r.kategori == pilihan) r,
    ];
    int hitung(StatusMargin s) => semua.where((r) => r.status == s).length;
    return RefreshIndicator(
      color: AppColors.ink,
      backgroundColor: AppColors.lime,
      onRefresh: () => ref.refresh(daftarResepProvider.future),
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + ruangBawah(context)),
        children: [
          Row(
            children: [
              Expanded(
                child: _KartuJumlah(
                  StatusMargin.aman,
                  hitung(StatusMargin.aman),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _KartuJumlah(
                  StatusMargin.tipis,
                  hitung(StatusMargin.tipis),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _KartuJumlah(
                  StatusMargin.rugi,
                  hitung(StatusMargin.rugi),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              // Chip boleh menyentuh tepi layar saat digulir.
              clipBehavior: Clip.none,
              itemCount: kategori.length + 1,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final k = i == 0 ? null : kategori[i - 1];
                return _Chip(
                  label: k ?? 'Semua ${semua.length}',
                  terpilih: pilihan == k,
                  onTap: () => setState(() => _kategori = k),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          for (final r in tampil) ...[
            _KartuResep(r),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _Kepala extends StatelessWidget {
  const _Kepala({required this.onTambah});

  final VoidCallback onTambah;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text('Resep', style: gayaJudul(size: 30)),
            ),
          ),
          Tekan(
            label: 'Tambah resep',
            onTap: onTambah,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.ink,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                LucideIcons.plus,
                color: AppColors.lime,
                size: 22,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartu jumlah resep per status: Aman (gelap), Tipis (oranye), Rugi (merah).
class _KartuJumlah extends StatelessWidget {
  const _KartuJumlah(this.status, this.jumlah);

  final StatusMargin status;
  final int jumlah;

  @override
  Widget build(BuildContext context) {
    final (latar, label, angka) = switch (status) {
      StatusMargin.aman => (
        AppColors.ink,
        AppColors.onInkMuted,
        AppColors.lime,
      ),
      StatusMargin.tipis => (
        const Color(0xFFFFE7D6),
        const Color(0xFFB4400B),
        const Color(0xFF8A2E06),
      ),
      _ => (
        const Color(0xFFFFE1DE),
        const Color(0xFFB42318),
        const Color(0xFF8F1B12),
      ),
    };
    return Semantics(
      label: '$jumlah resep ${status.label.toLowerCase()}',
      container: true,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: latar,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              status.label,
              style: gayaTeks(
                size: 11,
                weight: status == StatusMargin.aman
                    ? FontWeight.w400
                    : FontWeight.w600,
                color: label,
              ),
            ),
            const SizedBox(height: 2),
            AngkaBergulir(
              nilai: jumlah.toDouble(),
              format: (v) => '${v.round()}',
              style: gayaJudul(size: 24, color: angka),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.terpilih,
    required this.onTap,
  });

  final String label;
  final bool terpilih;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: terpilih,
      child: Tekan(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: terpilih ? AppColors.ink : AppColors.card,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: gayaTeks(
              size: 13,
              weight: FontWeight.w600,
              color: terpilih ? Colors.white : AppColors.ink,
            ),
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
    final (ikon, warna) = ikonKategori(r.kategori);
    final galat = r.galat;
    final keterangan =
        galat ??
        'Modal ${formatRupiah(r.hppPerPorsi ?? 0)} · '
            '${r.hargaJual == null ? 'harga belum diisi' : 'jual ${formatRupiah(r.hargaJual!)}'}';
    return Tekan(
      label: r.nama,
      onTap: () => context.push('/resep/${r.id}'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            IconTile(ikon: ikon, warna: warna),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: gayaTeks(weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    keterangan,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: gayaTeks(
                      size: 12,
                      color: galat == null
                          ? AppColors.muted
                          : const Color(0xFFB42318),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            LabelStatus(r.status, margin: r.marginAktualPersen),
          ],
        ),
      ),
    );
  }
}
