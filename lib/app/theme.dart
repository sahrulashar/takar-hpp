import 'package:material_ui/material_ui.dart';

/// Warna utama: cokelat karamel, cocok untuk usaha makanan.
const _benih = Color(0xFF9A5B2E);

ThemeData buatTema() {
  final warna = ColorScheme.fromSeed(seedColor: _benih);
  const sudut = BorderRadius.all(Radius.circular(12));
  const tombolBesar = Size(64, 52);
  return ThemeData(
    colorScheme: warna,
    useMaterial3: true,
    visualDensity: VisualDensity.standard,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: warna.surface,
      scrolledUnderElevation: 2,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      border: const OutlineInputBorder(borderRadius: sudut),
      filled: true,
      fillColor: warna.surfaceContainerLowest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: tombolBesar,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: tombolBesar),
    ),
    cardTheme: const CardThemeData(
      margin: EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: sudut),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// Token warna desain baru (design/DESIGN.md bagian 1).
abstract final class AppColors {
  static const ink = Color(0xFF121412);
  static const inkSoft = Color(0xFF2A2E28);
  static const lime = Color(0xFFCFF465);
  static const limeSoft = Color(0xFFE4FA9E);
  static const limeDeep = Color(0xFF3F5A00);
  static const page = Color(0xFFF3F4EE);
  static const dot = Color(0xFFD3D6CB);
  static const card = Color(0xFFFFFFFF);
  static const muted = Color(0xFF5E625C);
  static const neutralTile = Color(0xFFECEDE8);

  /// Teks lembut di atas kartu gelap & batang grafik yang tidak disorot.
  static const onInkMuted = Color(0xFFB9BDB5);
  static const inkBar = Color(0xFF3A3E38);

  /// Warna status di atas kartu gelap (chip ringkasan di kartu hero).
  static const tipisOnInk = Color(0xFFFFB77A);
  static const rugiOnInk = Color(0xFFFF9A90);
}

/// Pasangan warna tile ikon (latar, ikon) per kelompok kategori.
enum TileWarna {
  lime(Color(0xFFEEF9C9), Color(0xFF4D6B00)),
  oranye(Color(0xFFFFE7D6), Color(0xFFC2410C)),
  biru(Color(0xFFDDE7FF), Color(0xFF2F55D4)),
  ungu(Color(0xFFECE3FF), Color(0xFF6D3FD1)),
  kuning(Color(0xFFFFF2C2), Color(0xFF8A5A00)),
  merah(Color(0xFFFFE1DE), Color(0xFFB42318)),
  netral(AppColors.neutralTile, AppColors.muted);

  const TileWarna(this.latar, this.ikon);

  final Color latar;
  final Color ikon;
}

/// Token gerak (design/DESIGN.md bagian 8).
abstract final class AppMotion {
  static const tap = Duration(milliseconds: 120);
  static const fast = Duration(milliseconds: 180);
  static const base = Duration(milliseconds: 280);
  static const page = Duration(milliseconds: 380);
  static const count = Duration(milliseconds: 450);

  static const tapCurve = Curves.easeOut;
  static const baseCurve = Curves.easeOutCubic;
  static const countCurve = Curves.easeOutQuart;

  /// Durasi yang menghormati pengaturan "kurangi animasi" di HP.
  static Duration of(BuildContext context, Duration d) =>
      MediaQuery.of(context).disableAnimations ? Duration.zero : d;
}
