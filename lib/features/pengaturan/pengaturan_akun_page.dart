import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/desain.dart';
import '../akun/bagian_akun.dart';
import 'cadangan.dart';
import 'menu.dart';

/// "Pengaturan" (dibuka dari ikon gerigi di tab Lainnya): akun, keamanan,
/// alamat server, dan halaman kebijakan.
class PengaturanAkunPage extends StatelessWidget {
  const PengaturanAkunPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.page,
      body: PatternBackground(
        lingkaranAtas: TileWarna.lime.latar,
        lingkaranBawah: TileWarna.biru.latar,
        ikon: const [LucideIcons.settings],
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            children: const [
              KepalaHalaman(judul: 'Pengaturan'),
              SizedBox(height: 16),
              BagianAkun(
                tambahan: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [JudulMenu('Server'), BarisAlamatServer()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
