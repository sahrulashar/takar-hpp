import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/desain.dart';
import 'theme.dart';

/// Navigasi bawah melayang: kapsul gelap (tinggi 68, radius 24, margin 20)
/// dengan tombol tambah lime 54×54 di tengah.
class NavMelayang extends StatefulWidget {
  const NavMelayang({super.key, required this.indeks, required this.onPilih});

  /// Cabang aktif: 0 Beranda, 1 Resep, 2 Bahan, 3 Pengaturan.
  final int indeks;
  final ValueChanged<int> onPilih;

  @override
  State<NavMelayang> createState() => _NavMelayangState();
}

class _NavMelayangState extends State<NavMelayang> {
  bool _menuTerbuka = false;

  Future<void> _bukaMenuTambah() async {
    HapticFeedback.selectionClick();
    setState(() => _menuTerbuka = true);
    final tujuan = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _MenuTambah(),
    );
    if (!mounted) return;
    setState(() => _menuTerbuka = false);
    if (tujuan != null) context.push(tujuan);
  }

  @override
  Widget build(BuildContext context) {
    final bawah = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 22 + bawah),
      child: Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _Tab(LucideIcons.house, 'Beranda', 0, widget),
            _Tab(LucideIcons.bookOpen, 'Resep', 1, widget),
            Tekan(
              label: 'Tambah resep atau bahan',
              onTap: _bukaMenuTambah,
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: AppColors.lime,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: AnimatedRotation(
                  turns: _menuTerbuka ? 0.25 : 0,
                  duration: AppMotion.of(context, AppMotion.base),
                  curve: AppMotion.baseCurve,
                  child: const Icon(
                    LucideIcons.plus,
                    size: 26,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ),
            _Tab(LucideIcons.shoppingBasket, 'Bahan', 2, widget),
            _Tab(LucideIcons.layoutGrid, 'Lainnya', 3, widget),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab(this.ikon, this.label, this.indeks, this.nav);

  final IconData ikon;
  final String label;
  final int indeks;
  final NavMelayang nav;

  @override
  Widget build(BuildContext context) {
    final aktif = nav.indeks == indeks;
    return Tooltip(
      message: label,
      child: Semantics(
        selected: aktif,
        child: Tekan(
          label: label,
          onTap: () => nav.onPilih(indeks),
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.fast),
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: aktif ? AppColors.inkSoft : const Color(0x00000000),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              ikon,
              size: 22,
              color: aktif ? AppColors.lime : const Color(0xFF8C9089),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuTambah extends StatelessWidget {
  const _MenuTambah();

  @override
  Widget build(BuildContext context) {
    Widget pilihan(
      IconData ikon,
      TileWarna warna,
      String judul,
      String sub,
      String tujuan,
    ) => Tekan(
      label: judul,
      onTap: () => Navigator.pop(context, tujuan),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            IconTile(ikon: ikon, warna: warna, ukuran: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(judul, style: gayaTeks(weight: FontWeight.w700)),
                  Text(sub, style: gayaTeks(size: 12, color: AppColors.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Tambah', style: gayaJudul(size: 19)),
            const SizedBox(height: 8),
            pilihan(
              LucideIcons.bookOpen,
              TileWarna.lime,
              'Resep baru',
              'Hitung HPP dan harga jual menu',
              '/resep/baru',
            ),
            pilihan(
              LucideIcons.shoppingBasket,
              TileWarna.oranye,
              'Bahan baru',
              'Catat bahan dan harga belinya',
              '/bahan/baru',
            ),
          ],
        ),
      ),
    );
  }
}
