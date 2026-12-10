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

/// Daftar bahan (design/layar/06): cari, filter kategori, harga terakhir & tren.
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
    // Kenaikan harga dihitung server untuk beranda; dipakai ulang di sini.
    // `null` selama belum termuat (lalu tidak ada label tren sama sekali).
    final naik = ref
        .watch(dashboardProvider)
        .whenData((d) => {for (final b in d.bahanNaik) b.bahanId: b.persenNaik})
        .value;
    final adaBahan = bahan.value?.isNotEmpty ?? false;
    return Scaffold(
      backgroundColor: AppColors.page,
      body: PatternBackground(
        lingkaranBawah: TileWarna.biru.latar,
        ikon: const [LucideIcons.shoppingBasket, LucideIcons.wheat],
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                    child: _Kepala(onTambah: () => context.push('/bahan/baru')),
                  ),
                  Expanded(
                    child: switch (bahan) {
                      AsyncData(:final value) when value.isEmpty => ListView(
                        children: [
                          KeadaanKosong(
                            ikon: LucideIcons.shoppingBasket,
                            pesan:
                                'Belum ada bahan. Mulai dengan menambahkan '
                                'bahan yang paling sering kamu beli.',
                            aksi: FilledButton.icon(
                              onPressed: () => context.push('/bahan/baru'),
                              icon: const Icon(LucideIcons.plus),
                              label: const Text('Tambah bahan pertama'),
                            ),
                          ),
                        ],
                      ),
                      AsyncData(:final value) => _daftar(
                        context,
                        value,
                        kategori,
                        naik,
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
                ],
              ),
              if (adaBahan)
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 12 + ruangBawah(context),
                  child: const _TombolUpdateHarga(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _daftar(
    BuildContext context,
    List<Bahan> semua,
    List<String> kat,
    Map<int, double>? naik,
  ) {
    final tampil = _saring(semua);
    return RefreshIndicator(
      color: AppColors.ink,
      backgroundColor: AppColors.lime,
      onRefresh: () async {
        ref.invalidate(dashboardProvider);
        // ignore: unused_result
        await ref.refresh(daftarBahanProvider.future);
      },
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: _KotakCari(onChanged: (v) => setState(() => _cari = v)),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: kat.length + 1,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final k = i == 0 ? null : kat[i - 1];
                  return _ChipKategori(
                    kategori: k,
                    terpilih: _kategori == k,
                    onTap: () => setState(() => _kategori = k),
                  );
                },
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
          if (tampil.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'Tidak ada bahan yang cocok.',
                  textAlign: TextAlign.center,
                  style: gayaTeks(size: 14, color: AppColors.muted),
                ),
              ),
            ),
          SliverPadding(
            // Ruang untuk tombol update harga + navigasi melayang.
            padding: EdgeInsets.fromLTRB(20, 0, 20, 90 + ruangBawah(context)),
            sliver: SliverList.separated(
              itemCount: tampil.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final b = tampil[i];
                return _KartuBahan(
                  b,
                  // Data tren belum termuat → tanpa label.
                  tren: naik == null ? null : (naik[b.id] ?? 0),
                );
              },
            ),
          ),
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
              child: Text('Bahan', style: gayaJudul(size: 30)),
            ),
          ),
          Tekan(
            label: 'Tambah bahan',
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

class _KotakCari extends StatelessWidget {
  const _KotakCari({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.search, size: 18, color: AppColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: gayaTeks(size: 14),
              decoration: InputDecoration(
                hintText: 'Mentega, telur, cabai…',
                hintStyle: gayaTeks(size: 14, color: AppColors.muted),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Chip filter kategori; "Semua" saat [kategori] null.
class _ChipKategori extends StatelessWidget {
  const _ChipKategori({
    required this.kategori,
    required this.terpilih,
    required this.onTap,
  });

  final String? kategori;
  final bool terpilih;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = kategori;
    final (ikon, warna) = k == null ? (null, null) : ikonKategori(k);
    return Semantics(
      selected: terpilih,
      child: Tekan(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          padding: EdgeInsets.symmetric(horizontal: k == null ? 14 : 12),
          decoration: BoxDecoration(
            color: terpilih ? AppColors.ink : AppColors.card,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (ikon != null) ...[
                Icon(
                  ikon,
                  size: 15,
                  color: terpilih ? AppColors.lime : warna!.ikon,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                k ?? 'Semua',
                style: gayaTeks(
                  size: 13,
                  weight: FontWeight.w600,
                  color: terpilih ? Colors.white : AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KartuBahan extends StatelessWidget {
  const _KartuBahan(this.b, {required this.tren});

  final Bahan b;

  /// Persen kenaikan harga terakhir (0 = stabil), `null` = belum diketahui.
  final double? tren;

  @override
  Widget build(BuildContext context) {
    final (ikon, warna) = ikonKategori(b.kategori);
    final kemasan = b.jumlahBeli == 1
        ? b.satuanBeli
        : '${formatJumlah(b.jumlahBeli)} ${b.satuanBeli}';
    final keterangan = b.susutPersen > 0
        ? 'susut ${formatPersen(b.susutPersen)}'
        : formatTanggalRelatif(b.diperbaruiPada);
    return Tekan(
      label: b.nama,
      onTap: () => context.push('/bahan/${b.id}'),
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
                    b.nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: gayaTeks(weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${formatRupiah(b.hargaBeli)} / $kemasan · $keterangan',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: gayaTeks(size: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            if (tren != null) ...[const SizedBox(width: 8), _LabelTren(tren!)],
          ],
        ),
      ),
    );
  }
}

/// "↑ 25%" merah bila harga naik, "Stabil" abu-abu bila tidak.
class _LabelTren extends StatelessWidget {
  const _LabelTren(this.persen);

  final double persen;

  @override
  Widget build(BuildContext context) {
    final naik = persen.round() > 0;
    final warna = naik ? TileWarna.merah : TileWarna.netral;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: warna.latar,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (naik) ...[
            Icon(LucideIcons.arrowUp, size: 12, color: warna.ikon),
            const SizedBox(width: 3),
          ],
          Text(
            naik ? persenBulat(persen) : 'Stabil',
            semanticsLabel: naik ? 'naik ${persenBulat(persen)}' : null,
            style: gayaTeks(
              size: 12,
              weight: FontWeight.w700,
              color: warna.ikon,
            ),
          ),
        ],
      ),
    );
  }
}

class _TombolUpdateHarga extends StatelessWidget {
  const _TombolUpdateHarga();

  @override
  Widget build(BuildContext context) {
    return Tekan(
      label: 'Update harga pasar hari ini',
      onTap: () => context.push('/bahan/harga-pasar'),
      child: Container(
        height: 58,
        decoration: BoxDecoration(
          color: AppColors.lime,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(LucideIcons.rotateCw, size: 20, color: AppColors.ink),
            const SizedBox(width: 10),
            Text(
              'Update harga pasar hari ini',
              style: gayaTeks(weight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
