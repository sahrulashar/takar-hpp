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
