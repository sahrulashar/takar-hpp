import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/desain.dart';

/// Judul kecil abu di atas kartu menu, dengan aksi opsional di kanan.
class JudulMenu extends StatelessWidget {
  const JudulMenu(this.teks, {super.key, this.aksi});

  final String teks;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 10),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                teks,
                style: gayaTeks(
                  size: 14,
                  weight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
            ),
          ),
          ?aksi,
        ],
      ),
    );
  }
}

/// Kartu putih berisi beberapa [BarisMenu] dengan garis pemisah tipis.
class KartuMenu extends StatelessWidget {
  const KartuMenu({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          for (final (i, c) in children.indexed) ...[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                indent: 12,
                endIndent: 12,
                color: AppColors.neutralTile,
              ),
            c,
          ],
        ],
      ),
    );
  }
}

/// Satu baris menu: ikon berwarna, judul (+ keterangan), nilai, panah.
class BarisMenu extends StatelessWidget {
  const BarisMenu({
    super.key,
    required this.ikon,
    required this.warna,
    required this.judul,
    this.keterangan,
    this.nilai,
    this.ikonKanan = LucideIcons.chevronRight,
    this.warnaJudul = AppColors.ink,
    required this.onTap,
  });

  final IconData ikon;
  final TileWarna warna;
  final String judul;
  final String? keterangan;
  final String? nilai;

  /// Null: tanpa ikon di kanan.
  final IconData? ikonKanan;
  final Color warnaJudul;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tekan(
      label: [judul, ?nilai].join(' '),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            IconTile(ikon: ikon, warna: warna, ukuran: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    judul,
                    style: gayaTeks(
                      size: 15,
                      weight: FontWeight.w500,
                      color: warnaJudul,
                    ),
                  ),
                  if (keterangan != null)
                    Text(
                      keterangan!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: gayaTeks(size: 12, color: AppColors.muted),
                    ),
                ],
              ),
            ),
            if (nilai != null) ...[
              const SizedBox(width: 8),
              Text(nilai!, style: gayaTeks(size: 15, weight: FontWeight.w700)),
            ],
            if (ikonKanan != null) ...[
              const SizedBox(width: 6),
              Icon(ikonKanan, size: 18, color: AppColors.muted),
            ],
          ],
        ),
      ),
    );
  }
}
